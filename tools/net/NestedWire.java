import java.io.ByteArrayInputStream;
import java.lang.reflect.Proxy;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.IdentityHashMap;
import java.util.List;

import knox.java.KnoxBodyBag;
import knox.java.KnoxWeaponSpread;
import se.krka.kahlua.converter.KahluaConverterManager;
import se.krka.kahlua.integration.LuaCaller;
import se.krka.kahlua.j2se.J2SEPlatform;
import se.krka.kahlua.luaj.compiler.LuaCompiler;
import se.krka.kahlua.vm.*;
import zombie.Lua.LuaManager;
import zombie.characters.IsoPlayer;
import zombie.characters.WornItems.BodyLocationGroup;
import zombie.characters.WornItems.BodyLocations;
import zombie.characters.WornItems.WornItem;
import zombie.characters.WornItems.WornItems;
import zombie.core.ActionManager;
import zombie.core.NetTimedAction;
import zombie.core.TransactionManager;
import zombie.core.Transaction.TransactionState;
import zombie.core.network.ByteBufferReader;
import zombie.core.network.ByteBufferWriter;
import zombie.core.skinnedmodel.population.*;
import zombie.core.skinnedmodel.visual.HumanVisual;
import zombie.inventory.InventoryItem;
import zombie.inventory.ItemContainer;
import zombie.inventory.types.Clothing;
import zombie.inventory.types.DrainableComboItem;
import zombie.inventory.types.Food;
import zombie.inventory.types.HandWeapon;
import zombie.inventory.types.InventoryContainer;
import zombie.inventory.types.WeaponPart;
import zombie.iso.*;
import zombie.iso.objects.IsoDeadBody;
import zombie.iso.objects.IsoWorldInventoryObject;
import zombie.network.*;
import zombie.network.fields.vehicle.VehicleID;
import zombie.network.fields.vehicle.VehiclePartModData;
import zombie.network.packets.*;
import zombie.scripting.objects.Item;
import zombie.scripting.objects.ItemBodyLocation;
import zombie.scripting.objects.ItemTag;
import zombie.scripting.objects.ItemType;
import zombie.scripting.objects.ScriptModule;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehicleDoor;
import zombie.vehicles.VehicleIDMap;
import zombie.vehicles.VehicleManager;
import zombie.vehicles.VehiclePart;
import zombie.vehicles.VehicleWindow;
import zombie.world.WorldDictionary;

/**
 * Two clients and a server with independent inventories, using the installed
 * B42 classes in an isolated JVM. No world load, sockets, game process, profile
 * or saves. The test drives time and delivery explicitly. The native action
 * and item packets write and parse their actual bytes. Server Lua is loaded
 * separately. The two clients share UI code, each with its own local player
 * and copy of the world. See nested.lua.
 */
public class NestedWire {
    static final J2SEPlatform platform = new J2SEPlatform();
    // The dedicated server has no client-only Lua files or UI globals.
    static class VM {
        final KahluaTable env = platform.newEnvironment();
        final KahluaThread thread = new KahluaThread(platform, env);
        final KahluaThread debugger = new KahluaThread(platform, env);
        final KahluaConverterManager mgr = new KahluaConverterManager();
        final LuaCaller caller = new LuaCaller(mgr);
        final LuaManager.Exposer exp = new LuaManager.Exposer(mgr, platform, env);

        void use() {
            LuaManager.platform = platform;
            LuaManager.env = env;
            LuaManager.thread = thread;
            LuaManager.debugthread = debugger;
            LuaManager.debugcaller = caller;
            debugger.debugOwnerThread = Thread.currentThread();
            thread.debugOwnerThread = Thread.currentThread();
            zombie.ui.UIManager.defaultthread = thread;
            LuaManager.converterManager = mgr;
            LuaManager.caller = caller;
            LuaManager.exposer = exp;
        }
    }

    static final VM clientLua = new VM(), serverLua = new VM();
    static final KahluaTable env = clientLua.env;

    static void onServer(Runnable fn) {
        serverLua.use();
        try { fn.run(); } finally { clientLua.use(); }
    }
    static final List<Packet> outgoing = new ArrayList<>();
    static final ByteBuffer buffer = ByteBuffer.allocate(1024 * 1024);
    static final IsoPlayer[] players = new IsoPlayer[2];
    static World server, a, b, active;
    static IsoCell cell;
    static int checks;

    static void check(boolean ok, String message) {
        if (!ok) throw new AssertionError(message);
        ++checks;
    }

    // Only the test's own definitions, no installed scripts or save dictionary.
    static class Info extends zombie.world.ItemInfo {
        Info(Item script) {
            registryId = script.getRegistry_id();
            fullType = script.getFullName();
            scriptItem = script;
            isLoaded = true;
        }
    }

    static class Registry extends zombie.world.DictionaryData {
        Registry() throws Exception {
            ScriptModule m = new ScriptModule();
            m.name = "Base";
            zombie.scripting.ScriptManager.instance.moduleMap.put(m.name, m);
            // WeaponPart.canAttach checks the script manager's item bucket.
            var items = zombie.scripting.ScriptManager.class.getDeclaredField("items");
            items.setAccessible(true);
            ((zombie.scripting.ScriptBucketCollection<?>)items.get(zombie.scripting.ScriptManager.instance)).registerModule(m);
            for (String name : List.of("Book", "Bandage", "BandageDirty",
                    "Bag", "Toolbox", "Nails", "Hammer", "Snack", "Bottle", "Pistol", "Coat",
                    "Clock", "Watch", "Scope", "Shotgun", "DoubleBarrelShotgun", "ChokeTubeFull", "ChokeTubeImproved")) {
                Item script = new Item();
                script.setModule(m);
                script.setName(name);
                script.setRegistry_id((short)(itemIdToInfoMap.size() + 1));
                script.setDisplayName(name);
                script.setItemType(switch (name) {
                    case "Bag", "Toolbox" -> ItemType.CONTAINER;
                    case "Snack" -> ItemType.FOOD;
                    case "Bottle" -> ItemType.DRAINABLE;
                    case "Pistol", "Shotgun", "DoubleBarrelShotgun" -> ItemType.WEAPON;
                    case "Scope", "ChokeTubeFull", "ChokeTubeImproved" -> ItemType.WEAPON_PART;
                    case "Book" -> ItemType.LITERATURE;
                    case "Coat" -> ItemType.CLOTHING;
                    case "Clock" -> ItemType.ALARM_CLOCK;
                    case "Watch" -> ItemType.ALARM_CLOCK_CLOTHING;
                    default -> ItemType.NORMAL;
                });
                if (name.endsWith("Shotgun") || name.startsWith("ChokeTube"))
                    field(zombie.scripting.entity.GameEntityScript.class, script, "modId", "pz-vanilla");
                if (name.endsWith("Shotgun")) {
                    script.ranged = script.rangeFalloff = true;
                    script.maxRange = name.equals("Shotgun") ? 12f : 15f;
                    script.projectileCount = 9;
                    script.projectileSpread = name.equals("Shotgun") ? 1f : .6f;
                    script.projectileWeightCenter = 1f;
                }
                if (name.startsWith("ChokeTube")) {
                    field(Item.class, script, "partType", "Canon");
                    field(Item.class, script, "mountOn", new ArrayList<>(List.of("Base.Shotgun", "Base.DoubleBarrelShotgun")));
                    field(Item.class, script, "projectileSpreadModifier", name.endsWith("Full") ? -.4f : -.2f);
                    field(Item.class, script, "maxRangeModifier", name.endsWith("Full") ? 2f : 1f);
                }
                if (name.equals("BandageDirty")) script.itemAfterCleaning = "Base.Bandage";
                if (name.equals("Coat")) script.setBodyLocation(ItemBodyLocation.JACKET);
                if (name.equals("Watch")) script.setBodyLocation(ItemBodyLocation.LEFT_WRIST);
                if (name.equals("Scope")) {
                    field(Item.class, script, "partType", "Scope");
                    field(Item.class, script, "mountOn", new ArrayList<String>());
                }
                script.capacity = 20;
                script.setActualWeight(name.equals("Nails") ? .05f : 1f);
                m.items.getScriptMap().put(name, script);
                var info = new Info(script);
                itemIdToInfoMap.put(script.getRegistry_id(), info);
                itemTypeToInfoMap.put(script.getFullName(), info);
            }
        }
    }

    // A mod removes its own item from the target in its add hook. Force a
    // mid-batch failure after the first item has already changed containers.
    public static final class Refused extends InventoryItem {
        final ItemContainer original;
        public Refused(ItemContainer original) {
            super("Base", "Nails", "Nails", "Item_Nails");
            this.original = original;
            var script = zombie.scripting.ScriptManager.instance.FindItem("Base.Nails", false);
            setScriptItem(script);
            setRegistry_id(script);
            setWeight(.05f);
            setActualWeight(.05f);
        }
        @Override public void OnAddedToContainer(ItemContainer c) {
            super.OnAddedToContainer(c);
            if (c != original) c.Remove(this);
        }
    }

    static IsoPlayer player(int index, IsoGridSquare square) {
        // A character without installed animations, outfit definitions or sound.
        IsoWorld.instance.currentCell = null;
        var desc = new zombie.characters.SurvivorDesc();
        var hv = desc.getHumanVisual();
        var color = new zombie.core.ImmutableColor(1f, 1f, 1f);
        hv.setHairColor(color);
        hv.setBeardColor(color);
        hv.setNaturalHairColor(color);
        hv.setNaturalBeardColor(color);
        hv.setHairModel("Test");
        hv.setBeardModel("Test");
        hv.setSkinTextureIndex(0);
        hv.setSkinTextureName("Test");
        var p = new IsoPlayer(null, desc, 0, 0, 0);
        p.setUsername("Player" + index);
        p.setOnlineID((short)(7 + index));
        p.setCurrentSquare(square);
        p.setCurrent(square);
        p.getInventory().setType("inventory");
        p.getInventory().setCapacity(50);
        return p;
    }

    static class World {
        final IsoGridSquare square = new IsoGridSquare(null, null, 0, 0, 0);
        final IsoChunk chunk = new IsoChunk(cell);
        final IsoGridSquare adjacent = new IsoGridSquare(null, null, 1, 0, 0);
        final ItemContainer shelf = furniture("shelves", square), cabinet = furniture("counter", adjacent);
        final ItemContainer drawer = new ItemContainer("drawer", square, shelf.getParent());
        final int index;
        final IsoPlayer owner;
        OtherRoots roots;

        World(int index) {
            this.index = index;
            drawer.setCapacity(10);
            shelf.getParent().addSecondaryContainer(drawer);
            chunk.loaded = true;
            chunk.setSquare(0, 0, 0, square);
            chunk.setSquare(1, 0, 0, adjacent);
            owner = index < 0 ? null : player(index, square);
        }

        ItemContainer furniture(String kind, IsoGridSquare square) {
            IsoObject obj = kind.equals("counter") ? new zombie.iso.objects.IsoThumpable(cell) : new IsoObject();
            obj.setSquare(square);
            square.getObjects().add(obj);
            ItemContainer c = new ItemContainer(kind, square, obj);
            c.setCapacity(100);
            obj.setContainer(c);
            return c;
        }

        void use() {
            active = this;
            GameServer.server = index < 0;
            GameClient.client = !GameServer.server;
            if (owner != null) {
                IsoPlayer.setLocalPlayer(0, owner);
                GameClient.IDToPlayerMap.put((short)owner.getOnlineID(), owner);
                int n = IsoChunkMap.chunkGridWidth;
                cell.getChunkMap(0).getChunks()[n / 2 * (n + 1)] = chunk;
            }
            check(cell.getGridSquare(0, 0, 0) == square, "wrong world");
            env.rawset("owner", owner);
            env.rawset("shelf", shelf);
            env.rawset("cabinet", cabinet);
            env.rawset("drawer", drawer);
            if (roots != null) roots.use();
        }
    }

    // Test the other three container addresses independently of the furniture
    // fixture. None of these objects or their contents is shared between VMs.
    static class OtherRoots {
        final World world;
        final IsoDeadBody body;
        final IsoWorldInventoryObject dropped;
        final BaseVehicle car, nearby;
        final ItemContainer corpse, ground, trunk, glovebox, trailer;
        boolean parked;

        OtherRoots(World w) {
            world = w;
            w.use();
            var sq = w.square;
            for (var s : List.of(sq, w.adjacent)) {
                s.setSolidFloor(true);
                s.setSolidFloorCached(true);
            }
            body = new IsoDeadBody(cell);
            body.setSquare(sq);
            body.setCurrent(sq);
            sq.getStaticMovingObjects().add(body);
            corpse = new ItemContainer("inventorymale", sq, body);
            body.setContainer(corpse);

            dropped = new IsoWorldInventoryObject(cell);
            dropped.item = zombie.inventory.InventoryItemFactory.CreateItem("Base.Bag");
            dropped.item.setID(52000);
            dropped.setSquare(sq);
            dropped.item.setWorldItem(dropped);
            sq.getWorldObjects().add(dropped);
            sq.getObjects().add(dropped);
            ground = ((InventoryContainer)dropped.item).getInventory();
            // ISInventoryPage temporarily adds the world item to a floor list.
            if (w == b) new ItemContainer("floor", sq, null).AddItem(dropped.item);

            car = vehicle(sq, 19);
            nearby = vehicle(w.adjacent, 20);
            trunk = compartment(car, sq, "TruckBed");
            glovebox = compartment(car, sq, "GloveBox");
            trailer = compartment(nearby, w.adjacent, "TrailerTrunk");
        }

        static BaseVehicle vehicle(IsoGridSquare sq, int id) {
            BaseVehicle car = new BaseVehicle(cell);
            car.vehicleId = (short)id;
            car.setKeyId(81005000 + id); // B42 replicates this even when each client rolls a new mechanics id.
            car.setX(sq.getX() + .5f);
            car.setY(sq.getY() + .5f);
            car.setZ(0);
            car.setCurrent(sq);
            car.setInitialMass(1000);
            return car;
        }

        static ItemContainer compartment(BaseVehicle car, IsoGridSquare sq, String id) {
            VehiclePart part = new VehiclePart(car);
            var def = new VehicleScript.Part();
            def.id = id;
            def.container = new VehicleScript.Container();
            def.container.capacity = 80;
            part.setScriptPart(def);
            car.getParts().add(part);
            var c = new ItemContainer(id, sq, car);
            c.setCapacity(80);
            part.setItemContainer(c);
            return c;
        }

        // IsoGridSquare.getVehicleContainer uses actual chunk membership
        // and polygon intersection. Only the server constructor skips Bullet.
        // On clients use these bounds during access checks, then detach the
        // controllers before receiving updates (no native physics world).
        void park(boolean visible) {
            if (parked == visible) return;
            boolean previous = GameServer.server;
            try {
                GameServer.server = true;
                for (var v : List.of(car, nearby)) {
                    if (visible) {
                        world.chunk.vehicles.add(v);
                        v.savedPhysicsZ = 0;
                        v.polyDirty = false;
                        var p = v.getPoly();
                        p.x1 = p.x4 = v.getX() - .45f;
                        p.x2 = p.x3 = v.getX() + .45f;
                        p.y1 = p.y2 = v.getY() - .45f;
                        p.y3 = p.y4 = v.getY() + .45f;
                        field(BaseVehicle.class, v, "physics", new zombie.core.physics.CarController(v));
                    } else {
                        world.chunk.vehicles.remove(v);
                        field(BaseVehicle.class, v, "physics", null);
                    }
                }
                parked = visible;
            } catch (Exception ex) {
                throw new AssertionError(ex);
            } finally { GameServer.server = previous; }
        }

        void use() {
            VehicleIDMap.instance.Reset();
            VehicleManager.instance.registerVehicle(car);
            VehicleManager.instance.registerVehicle(nearby);
            env.rawset("corpse", corpse);
            env.rawset("ground", ground);
            env.rawset("trunk", trunk);
            env.rawset("glovebox", glovebox);
            env.rawset("trailer", trailer);
            env.rawset("car", car);
        }

        boolean addressable(ItemContainer c) {
            return c == corpse || c == ground || c == trunk || c == glovebox || c == trailer;
        }

        void seat(IsoPlayer player) throws Exception {
            world.use();
            var part = new VehiclePart(car);
            var child = new VehiclePart(car);
            var dp = new VehicleScript.Part();
            dp.id = "DoorFrontRight";
            dp.area = "SeatFrontRight";
            var wp = new VehicleScript.Part();
            wp.id = "WindowFrontRight";
            part.setScriptPart(dp);
            child.setScriptPart(wp);
            car.getParts().add(part);
            car.getParts().add(child);
            part.addChild(child);
            field(VehiclePart.class, part, "door", new VehicleDoor(part));
            field(VehiclePart.class, child, "window", new VehicleWindow(child));
            field(VehiclePart.class, child, "condition", 100);
            var script = new VehicleScript();
            var passenger = new VehicleScript.Passenger();
            passenger.id = dp.area;
            passenger.door = dp.id;
            var area = new VehicleScript.Area();
            area.id = dp.area;
            area.x = area.w = area.h = 1;
            field(VehicleScript.class, script, "passengers", new ArrayList<>(List.of(passenger)));
            field(VehicleScript.class, script, "areas", new ArrayList<>(List.of(area)));
            field(BaseVehicle.class, car, "script", script);
            car.setSquare(world.square);
            car.jniTransform.origin.set(.5f, 0f, .5f);
            check(car.setPassenger(0, player, new org.joml.Vector3f()) && car.getSeat(player) == 0
                    && car.getSquareForArea(dp.area) == world.adjacent, "seat geometry");
        }

        // Only the modData field is dirty here. Exercise the exact B42
        // field writer/reader at the next simulated vehicle update.
        List<byte[]> vehicles() {
            List<byte[]> updates = new ArrayList<>();
            for (var v : List.of(car, nearby)) {
                if ((v.updateFlags & 16) == 0) continue;
                var id = new VehicleID();
                id.set(v);
                var writer = new ByteBufferWriter(buffer.clear());
                id.write(writer);
                new VehiclePartModData(id).write(writer);
                updates.add(Arrays.copyOf(buffer.array(), buffer.position()));
                for (int i = 0; i < v.getPartCount(); i++) v.getPartByIndex(i).clearFlags();
                v.updateFlags = 0;
            }
            return updates;
        }

        void update(byte[] bytes) {
            var reader = new ByteBufferReader(ByteBuffer.wrap(bytes));
            var id = new VehicleID();
            id.parse(reader, null);
            check(id.getVehicle() == car || id.getVehicle() == nearby, "wrong vehicle");
            new VehiclePartModData(id).parse(reader, null);
            check(!reader.bb.hasRemaining(), "trailing part data");
        }

        // No Java agent is attached to the fixture. Run its exit hooks
        // only after the actual B42 packet has inserted or swapped an item.
        void add(AddInventoryItemToContainerPacket recv) {
            var before = new IdentityHashMap<InventoryItem, ItemContainer>();
            for (var item : corpse.getItems())
                if (item instanceof InventoryContainer bag) before.put(bag, bag.getInventory());
            recv.processClient(null);
            KnoxBodyBag.Equipment.exit(recv);
            for (var item : corpse.getItems()) {
                if (!(item instanceof InventoryContainer bag)) continue;
                var previous = before.get(item);
                var current = bag.getInventory();
                if (previous == null) {
                    KnoxBodyBag.Insert.exit(item, corpse);
                } else if (current != previous) {
                    var incoming = current.getContainingItem();
                    check(incoming != bag && current.inventoryContainer != bag, "unexpected B42 body links");
                    KnoxBodyBag.Receive.exit(bag, current);
                    check(current.getContainingItem() == bag && current.inventoryContainer == bag
                            && incoming.getModData().rawget("knoxBodySnapshot") == null, "unlinked body bag");
                }
            }
        }

        void linkChecks() {
            var bag = (InventoryContainer)zombie.inventory.InventoryItemFactory.CreateItem("Base.Bag");
            var incoming = (InventoryContainer)zombie.inventory.InventoryItemFactory.CreateItem("Base.Bag");
            var contents = incoming.getInventory();
            bag.setID(52003);
            incoming.setID(52003);
            double id = body.getObjectIDAsLong();
            corpse.AddItem(bag);
            bag.setItemContainer(contents);
            var md = incoming.getModData();
            for (Object marker : new Object[]{null, "other", id + 1}) {
                md.rawset("knoxBodySnapshot", marker);
                KnoxBodyBag.Receive.exit(bag, contents);
                check(contents.getContainingItem() == incoming, "unrelated packet changed");
            }
            md.rawset("knoxBodySnapshot", id);
            incoming.setID(52004);
            KnoxBodyBag.Receive.exit(bag, contents);
            check(contents.getContainingItem() == incoming, "different bag ID");
            incoming.setID(52003);
            GameClient.client = false;
            KnoxBodyBag.Receive.exit(bag, contents);
            check(contents.getContainingItem() == incoming, "single-player links changed");
            GameServer.server = true;
            KnoxBodyBag.Receive.exit(bag, contents);
            check(contents.getContainingItem() == incoming, "server links changed");
            GameServer.server = false;
            GameClient.client = true;
            KnoxBodyBag.Receive.exit(bag, contents);
            check(contents.getContainingItem() == bag && contents.inventoryContainer == bag, "valid packet");
            corpse.Remove(bag);
        }
    }

    // B42 does not provide a public constructor for an in-memory server map.
    // These are private fields of this test JVM only.
    static void field(Class<?> type, Object obj, String name, Object value) throws Exception {
        var f = type.getDeclaredField(name);
        f.setAccessible(true);
        f.set(obj, value);
    }

    static void setup() throws Exception {
        GameServer.server = true;
        zombie.core.Core.soundDisabled = true;
        zombie.SoundManager.instance = new zombie.DummySoundManager();
        zombie.ZomboidFileSystem.instance.init();
        HairStyles.instance = new HairStyles();
        var hair = new HairStyle();
        hair.name = "Test";
        HairStyles.instance.maleStyles.add(hair);
        HairStyles.instance.femaleStyles.add(hair);
        BeardStyles.instance = new BeardStyles();
        var beard = new BeardStyle();
        beard.name = "Test";
        BeardStyles.instance.styles.add(beard);
        field(WorldDictionary.class, null, "data", new Registry());

        BodyLocations.getGroup("Human").getOrCreateLocation(ItemBodyLocation.JACKET);
        BodyLocations.getGroup("Human").getOrCreateLocation(ItemBodyLocation.LEFT_WRIST);
        cell = new IsoCell(50, 50);
        server = new World(-1);
        a = new World(0);
        b = new World(1);
        for (int i = 0; i < 2; ++i) {
            players[i] = player(i, server.square);
            GameServer.IDToPlayerMap.put((short)players[i].getOnlineID(), players[i]);
            env.rawset("player" + i, players[i]);
        }
        IsoWorld.instance.currentCell = cell;
        var cm = cell.getChunkMap(0);
        cm.ignore = false;
        cm.worldX = cm.worldY = 0;
        var meta = IsoWorld.instance.metaGrid;
        meta.minX = meta.minY = meta.maxX = meta.maxY = 0;
        var sc = new ServerMap.ServerCell();
        sc.isLoaded = true;
        sc.chunks[0][0] = server.chunk;
        field(ServerMap.class, ServerMap.instance, "grid", meta);
        field(ServerMap.class, ServerMap.instance, "width", 1);
        field(ServerMap.class, ServerMap.instance, "height", 1);
        ServerMap.instance.cellMap = new ServerMap.ServerCell[]{sc};
        server.use();
        env.rawset("far", new IsoGridSquare(null, null, 4, 0, 0));
        env.rawset("upstairs", new IsoGridSquare(null, null, 0, 0, 1));
    }

    static void expose(VM vm) {
        vm.use();
        var exp = vm.exp;
        var env = vm.env;
        zombie.Lua.KahluaNumberConverter.install(vm.mgr);
        for (var type : List.of(IsoObject.class, IsoGridSquare.class, ItemContainer.class, InventoryItem.class,
                ItemTag.class, ItemBodyLocation.class, WornItems.class, WornItem.class, BodyLocationGroup.class,
                HumanVisual.class, zombie.inventory.types.Literature.class, Food.class, DrainableComboItem.class, Item.class, HandWeapon.class, WeaponPart.class, Clothing.class,
                zombie.inventory.types.AlarmClock.class, zombie.inventory.types.AlarmClockClothing.class,
                InventoryContainer.class, Refused.class, zombie.characters.IsoGameCharacter.class, IsoMovingObject.class,
                IsoPlayer.class, zombie.iso.areas.SafeHouse.class, ServerOptions.class,
                zombie.scripting.objects.CharacterTrait.class, zombie.scripting.objects.MoodleType.class,
                zombie.characters.Moodles.Moodles.class, zombie.characters.BodyDamage.BodyDamage.class,
                zombie.characters.BodyDamage.BodyPart.class, zombie.characters.BodyDamage.BodyPartType.class,
                zombie.characters.DummyCharacterSoundEmitter.class, zombie.characters.BodyDamage.Metabolics.class,
                zombie.iso.objects.IsoThumpable.class, IsoDeadBody.class, IsoWorldInventoryObject.class,
                VehiclePart.class, VehicleDoor.class, VehicleWindow.class, BaseVehicle.class, IsoCell.class,
                java.util.ArrayList.class, java.util.List.class,
                zombie.core.Core.class, zombie.iso.areas.DesignationZoneAnimal.class)) {
            exp.typeMap.put(type.getSimpleName(), type);
            exp.setExposed(type);
            exp.exposeLikeJava(type, env);
        }
        exp.exposeGlobalFunctions(new LuaManager.GlobalObject());
    }

    // The game's action list is static. Give each side just its own action
    // while processing a packet, also when two concurrent requests overlap.
    static class WireAction extends NetTimedAction {
        final World sender;
        final NetTimedAction client;

        WireAction(World sender, NetTimedAction client) {
            this.sender = sender;
            this.client = client;
        }

        void reply() {
            write(new ByteBufferWriter(buffer.clear()));
            sender.use();
            var ack = new NetTimedActionPacket();
            ack.parse(new ByteBufferReader(buffer.flip()), null);
            ActionManager.clear();
            ActionManager.add(client);
            ack.processClient(null);
            check(!buffer.hasRemaining() && ActionManager.getAction(id, sender.owner) == client, "wrong reply");
            check(ActionManager.isDone(sender.owner, id) == (state == TransactionState.Done), "completion ack");
            check(ActionManager.isRejected(sender.owner, id) == (state == TransactionState.Reject), "rejection ack");
            if (state == TransactionState.Accept) {
                check(ActionManager.getDuration(sender.owner, id) == duration, "accepted duration");
            }
            ActionManager.clear();
            server.use();
        }

        boolean finish(boolean cancel) {
            check(active == server && state == TransactionState.Accept, "unaccepted action");
            ActionManager.add(this);
            if (cancel) {
                onServer(() -> ActionManager.stop(this));
                check(action.rawget("checked") == null, "serverStop did not run");
                return false;
            }
            forceComplete();
            onServer(ActionManager::update);
            check(state == TransactionState.Done || state == TransactionState.Reject, "action not finished");
            reply();
            return state == TransactionState.Done;
        }
    }

    static IConnection connection(IsoPlayer actor) {
        return (IConnection)Proxy.newProxyInstance(IConnection.class.getClassLoader(),
                new Class[]{IConnection.class}, (proxy, method, args) -> {
                    if (method.getName().equals("getPlayerAt")) return (int)args[0] == 0 ? actor : null;
                    throw new AssertionError(method.getName());
                });
    }

    static KahluaTable receive(KahluaTable action) {
        World sender = active;
        check(sender.owner != null, "request needs a client");
        String kind = action.getMetatable().getString("Type");
        boolean nativeAction = "KnoxDoorDrop".equals(kind) || "ISWearClothing".equals(kind) || "ISUpgradeWeapon".equals(kind)
                || "ISRemoveWeaponUpgrade".equals(kind) || "ISUnequipAction".equals(kind);
        boolean empty = "KnoxEmptyReturn".equals(kind);
        check(empty || nativeAction || "KnoxAlarm".equals(kind) || "KnoxNestedTransfer".equals(kind), "unexpected action");
        var driver = new zombie.characters.CharacterTimedActions.LuaTimedActionNew(action, sender.owner);
        try {
            var sync = driver.getClass().getDeclaredField("useCustomRemoteTimedActionSync");
            sync.setAccessible(true);
            if (empty) {
                check(sync.getBoolean(driver) && !driver.loopAction && driver.getTime() == 1, "empty return sent");
                return null;
            }
            check(!sync.getBoolean(driver) && !driver.loopAction && (nativeAction || driver.getTime() == -1),
                    "engine did not select a server timed action");
        } catch (ReflectiveOperationException e) {
            throw new AssertionError(e);
        }
        NetTimedAction client = new NetTimedAction();
        client.set(sender.owner, action);
        client.write(new ByteBufferWriter(buffer.clear()));
        server.use();
        IsoPlayer actor = players[sender.index];
        IConnection con = connection(actor);
        WireAction received = new WireAction(sender, client);
        onServer(() -> received.parse(new ByteBufferReader(buffer.flip()), con));
        check(!buffer.hasRemaining() && received.action != null, "action decode");
        check(received.type.equals(kind) && received.action.rawget("character") == actor,
                "wrong action or connection player");
        onServer(() -> ActionManager.start(received));
        check(received.duration > 0, "server duration");
        received.setState(TransactionState.Accept);
        received.reply();
        return received.action;
    }

    // Native first-level bags and direct vehicle parts. Drive approval
    // explicitly, using Transaction.set and the actual request/ack bytes.
    // Mirror Transaction.updateItem's ordinary Remove/addItem branch here:
    // the original also sends to GameServer.udpEngine, absent in this JVM.
    static class WireTransaction extends ItemTransactionPacket {
        void publish(String name, ItemContainer c, InventoryItem item) {
            var pk = packet(name);
            pk.setData(c, item);
            pk.write(new ByteBufferWriter(buffer.clear()));
            int target = c.getCharacter() == null ? -1 : (c.getCharacter() == players[0] ? 0 : 1);
            outgoing.add(new Packet(name, target, Arrays.copyOf(buffer.array(), buffer.position())));
        }

        void move() {
            for (var entry : entries) {
                var src = entry.sourceId.getContainer();
                var dest = entry.destinationId.getContainer();
                check(src != null && dest != null, "native container lookup");
                var item = src.getItemWithID(entry.itemId);
                check(item != null, "native item lookup");
                publish("sendRemoveItemFromContainer", src, item);
                src.Remove(item);
                check(dest.addItem(item) == item, "native insertion");
                publish("sendAddItemToContainer", dest, item);
            }
        }

        static byte perform(KahluaTable action, TransactionState state) {
            World sender = active;
            check(sender.owner != null && outgoing.isEmpty(), "native action requires client");
            var queue = (KahluaTable)action.rawget("queueList");
            var items = (KahluaTable)((KahluaTable)queue.rawget(1)).rawget("items");
            List<InventoryItem> list = new ArrayList<>();
            for (int i = 1; i <= items.len(); ++i) list.add((InventoryItem)items.rawget(i));
            var client = new WireTransaction();
            client.set(sender.owner, list, (ItemContainer)action.rawget("srcContainer"),
                    (ItemContainer)action.rawget("destContainer"), null, null, 0, 0, 0);
            TransactionManager.add(client);
            client.write(new ByteBufferWriter(buffer.clear()));
            server.use();
            var request = new WireTransaction();
            onServer(() -> request.parse(new ByteBufferReader(buffer.flip()), connection(players[sender.index])));
            check(!buffer.hasRemaining() && request.entries.size() == list.size(), "native request");
            if (state == TransactionState.Done) request.move();
            request.state = state;
            request.write(new ByteBufferWriter(buffer.clear()));
            sender.use();
            var ack = new ItemTransactionPacket();
            ack.parse(new ByteBufferReader(buffer.flip()), null);
            ack.processClient(null);
            check(!buffer.hasRemaining() && client.state == state, "native result");
            return client.id;
        }
    }

    record Packet(String kind, int owner, byte[] bytes) {}

    static INetworkPacket packet(String kind) {
        return switch (kind) {
            case "sendReplaceItemInContainer" -> new ReplaceInventoryItemInContainerPacket();
            case "sendRemoveItemFromContainer", "sendRemoveItemsFromContainer" -> new RemoveInventoryItemFromContainerPacket();
            case "sendAddItemToContainer", "sendAddItemsToContainer" -> new AddInventoryItemToContainerPacket();
            case "syncNative" -> new SyncItemModDataPacket();
            case "weapon" -> new SyncHandWeaponFieldsPacket();
            case "worldAdd" -> new AddItemToMapPacket();
            case "worldRemove" -> new RemoveItemFromSquarePacket();
            default -> throw new AssertionError(kind);
        };
    }

    static int send(String name, LuaCallFrame f, int n) {
        check(active == server, "only the server publishes");
        ItemContainer c = (ItemContainer) f.get(0);
        int target = c.getCharacter() == null ? -1 : (c.getCharacter() == players[0] ? 0 : 1);
        if (server.roots != null && target == -1 && name.equals("sendRemoveItemFromContainer")
                && c.getParent() == null && (c.inventoryContainer == null || c.inventoryContainer.getWorldItem() == null)) {
            // The game's shared floor action asks for this even with an
            // unaddressable source. The actual B42 method sends nothing.
            GameServer.sendRemoveItemFromContainer(c, (InventoryItem)f.get(1));
            return 0;
        }
        check(target >= 0 || c == server.shelf || c == server.drawer || c == server.cabinet ||
                        (server.roots != null && server.roots.addressable(c)),
                "unaddressable container");
        if (n == 3) check(f.get(1) == f.get(2), "snapshot identity");
        INetworkPacket pk = packet(name);
        Object[] args = new Object[n];
        for (int i = 0; i < n; ++i) args[i] = f.get(i);
        pk.setData(args);
        pk.write(new ByteBufferWriter(buffer.clear()));
        outgoing.add(new Packet(name, target, Arrays.copyOf(buffer.array(), buffer.position())));
        return 0;
    }

    // This JVM doesn't install the game agent. For a fresh packet or saved
    // item the pre-load value is the one from its script. Run the same exit
    // advice after the native read. Leave ordinary dedicated loads unpatched.
    static void loadedWeapon(Object item) {
        if (item instanceof HandWeapon gun)
            KnoxWeaponSpread.Load.exit(gun, gun.getScriptItem().projectileSpread);
    }

    static Object packetField(INetworkPacket packet, String name) {
        try {
            var field = packet.getClass().getDeclaredField(name);
            field.setAccessible(true);
            return field.get(packet);
        } catch (ReflectiveOperationException e) { throw new AssertionError(e); }
    }

    static int deliver() {
        int count = outgoing.size();
        List<byte[]> updates = server.roots == null ? List.of() : server.roots.vehicles();
        env.rawset("vehicleUpdates", (double)updates.size());
        for (World client : List.of(a, b)) {
            client.use();
            if (client.roots != null) client.roots.park(false);
            for (Packet p : outgoing) {
                if (p.owner >= 0 && p.owner != client.index) continue;
                INetworkPacket recv = packet(p.kind);
                ByteBuffer data = ByteBuffer.wrap(p.bytes);
                recv.parse(new ByteBufferReader(data), null);
                check(!data.hasRemaining(), "trailing bytes in " + p.kind);
                if (recv instanceof SyncHandWeaponFieldsPacket sync) {
                    var target = KnoxWeaponSpread.target(sync);
                    float prior = KnoxWeaponSpread.before(target);
                    sync.processClient(null);
                    KnoxWeaponSpread.Sync.exit(target, prior);
                } else if (recv instanceof AddInventoryItemToContainerPacket add) {
                    for (var item : (List<?>)packetField(add, "items")) loadedWeapon(item);
                    if (client.roots != null) client.roots.add(add);
                    else add.processClient(null);
                } else if (!(recv instanceof SyncItemModDataPacket)) {
                    if (recv instanceof ReplaceInventoryItemInContainerPacket)
                        loadedWeapon(((zombie.network.fields.PlayerItem)packetField(recv, "item")).getItem());
                    recv.processClient(null);
                }
            }
            for (byte[] bytes : updates) client.roots.update(bytes);
        }
        outgoing.clear();
        server.use();
        return count;
    }

    static void sendWorldAdd(IsoObject item) {
        var pk = new AddItemToMapPacket();
        pk.set(item);
        pk.write(new ByteBufferWriter(buffer.clear()));
        outgoing.add(new Packet("worldAdd", -1, Arrays.copyOf(buffer.array(), buffer.position())));
    }

    // Only the two test positions. The real passenger door follows the transform.
    static void driveForDrop(int x) {
        check((x == 0 || x == 2) && (active == server || active == a), "driver");
        var p = active == server ? players[0] : active.owner;
        var v = active.roots.car;
        var sq = active.chunk.getGridSquare(x, 0, 0);
        p.setX(x + .5f);
        p.setY(.5f);
        p.setCurrentSquare(sq);
        p.setCurrent(sq);
        v.jniTransform.origin.set(x + .5f, 0, .5f);
        v.setX(x + .5f);
        v.setY(.5f);
        v.setSquare(sq);
        v.setCurrent(sq);
    }

    // Intercept only the two socket sends. Add/remove the real object on
    // the server and use B42's map packets on the independent client squares.
    static void worldPackets() throws Exception {
        field(zombie.entity.GameEntityManager.class, null, "engine", new zombie.entity.Engine());
        var mt = (KahluaTable)serverLua.thread.getmetatable(server.square, false);
        var methods = (KahluaTable)mt.rawget("__index");
        methods.rawset("AddWorldInventoryItem", (JavaFunction)(f, n) -> {
            check(active == server && (n == 5 || n == 6), "world add");
            if (n == 6 && Boolean.TRUE.equals(((InventoryItem)f.get(1)).getModData().rawget("refuseDrop"))) {
                ((InventoryItem)f.get(1)).getModData().rawset("refuseDrop", null);
                f.push(null);
                return 1;
            }
            var sq = (IsoGridSquare) f.get(0);
            var item = sq.AddWorldInventoryItem((InventoryItem)f.get(1), ((Double)f.get(2)).floatValue(),
                    ((Double)f.get(3)).floatValue(), ((Double)f.get(4)).floatValue(), false);
            // The six-argument overload sends separately, after rotation.
            if (n == 5) sendWorldAdd(item.getWorldItem());
            else check(Boolean.FALSE.equals(f.get(5)), "special world item");
            f.push(item);
            return 1;
        });
        var world = (KahluaTable)serverLua.thread.getmetatable(server.roots.dropped, false);
        ((KahluaTable)world.rawget("__index")).rawset("transmitCompleteItemToClients", (JavaFunction)(f, n) -> {
            check(active == server && n == 1, "placed world item");
            sendWorldAdd((IsoObject)f.get(0));
            return 0;
        });
        methods.rawset("transmitRemoveItemFromSquare", (JavaFunction)(f, n) -> {
            var sq = (IsoGridSquare)f.get(0);
            var obj = (IsoObject)f.get(1);
            check(active == server && obj.getSquare() == sq && obj.getObjectIndex() >= 0, "world remove");
            int index = obj.getObjectIndex();
            var pk = new RemoveItemFromSquarePacket();
            pk.set(obj);
            pk.write(new ByteBufferWriter(buffer.clear()));
            outgoing.add(new Packet("worldRemove", -1, Arrays.copyOf(buffer.array(), buffer.position())));
            RemoveItemFromSquarePacket.removeItemFromMap(null, sq.getX(), sq.getY(), sq.getZ(), index);
            f.push((double)index);
            return 1;
        });
    }

    static void bridge() {
        env.rawset("floorBarrier", (JavaFunction)(f, n) -> {
            var properties = active.adjacent.getProperties();
            var flag = zombie.iso.SpriteDetails.IsoFlagType.valueOf((String)f.get(0));
            if (f.get(1) == Boolean.TRUE) properties.set(flag);
            else properties.unset(flag);
            return 0;
        });
        env.rawset("parkCars", (JavaFunction)(f, n) -> {
            active.roots.park(n == 0 || f.get(0) == Boolean.TRUE);
            return 0;
        });
        env.rawset("nativeTransaction", (JavaFunction)(f, n) -> {
            f.push((double)WireTransaction.perform((KahluaTable)f.get(0), TransactionState.valueOf((String)f.get(1))));
            return 1;
        });
        env.rawset("wireCommand", (JavaFunction)(f, n) -> {
            try {
                TableNetworkUtils.save((KahluaTable) f.get(0), new ByteBufferWriter(buffer.clear()));
                int bytes = buffer.position();
                // UdpConnection has 1,000,000 bytes including packet headers.
                check(bytes < 999_900, "command too large: " + bytes);
                var decoded = platform.newTable();
                TableNetworkUtils.load(decoded, new ByteBufferReader(buffer.flip()));
                check(!buffer.hasRemaining(), "incomplete command");
                f.push(decoded);
                f.push((double) bytes);
                return 2;
            } catch (java.io.IOException e) {
                throw new AssertionError(e);
            }
        });
        env.rawset("useWorld", (JavaFunction)(f, n) -> {
            switch ((String)f.get(0)) {
                case "A" -> a.use();
                case "B" -> b.use();
                case "S" -> server.use();
                default -> throw new AssertionError("world");
            }
            return 0;
        });
        env.rawset("spawn", (JavaFunction)(f, n) -> {
            check(active == server, "only the server creates items");
            InventoryItem item = "Refused".equals(f.get(1)) ? new Refused((ItemContainer) f.get(0)) :
                    zombie.inventory.InventoryItemFactory.CreateItem("Base." + f.get(1));
            item.setID(((Double)f.get(2)).intValue());
            check(((ItemContainer)f.get(0)).AddItem(item) == item, "fixture insertion");
            f.push(item);
            return 1;
        });
        // Compare with the original B42 address on the very same worlds.
        env.rawset("vanillaRoot", (JavaFunction)(f, n) -> {
            World sender = active;
            check(sender.owner != null && outgoing.isEmpty(), "address comparison needs a client");
            var out = new zombie.network.fields.ContainerID();
            out.set((ItemContainer) f.get(0));
            out.write(new ByteBufferWriter(buffer.clear()));
            server.use();
            try {
                var in = new zombie.network.fields.ContainerID();
                in.parse(new ByteBufferReader(buffer.flip()), null);
                check(!buffer.hasRemaining(), "address decode");
                f.push(in.getContainer());
            } finally { sender.use(); }
            return 1;
        });
        env.rawset("setOnline", (JavaFunction)(f, n) -> {
            check(active == server, "disconnect outside server");
            var p = (IsoPlayer) f.get(0);
            short id = (short) p.getOnlineID();
            if ((Boolean) f.get(1)) GameServer.IDToPlayerMap.put(id, p);
            else GameServer.IDToPlayerMap.remove(id);
            return 0;
        });
        env.rawset("savedPart", (JavaFunction)(f, n) -> {
            check(active == server && outgoing.isEmpty(), "part checkpoint in transit");
            try {
                var part = ((ItemContainer) f.get(0)).getVehiclePart();
                part.save(buffer.clear());
                var copy = new VehiclePart(part.getVehicle());
                copy.setScriptPart(part.getScriptPart());
                copy.load(buffer.flip(), IsoWorld.getWorldVersion());
                check(!buffer.hasRemaining(), "incomplete part readback");
                f.push(copy.getItemContainer());
                return 1;
            } catch (java.io.IOException e) {
                throw new AssertionError(e);
            }
        });
        // Use the same binary representation as a saved inventory. The source,
        // the reloaded copy and both clients must remain independent.
        env.rawset("savedCopy", (JavaFunction)(f, n) -> {
            check(active == server && outgoing.isEmpty(), "checkpoint in transit");
            try {
                var original = (ItemContainer) f.get(0);
                original.save(buffer.clear());
                var loaded = new ItemContainer();
                loaded.load(buffer.flip(), IsoWorld.getWorldVersion());
                check(!buffer.hasRemaining() && loaded.getItems().size() == original.getItems().size(),
                        "incomplete inventory readback");
                if (n > 1 && Boolean.TRUE.equals(f.get(1)))
                    for (var item : loaded.getItems()) loadedWeapon(item);
                f.push(loaded);
                return 1;
            } catch (java.io.IOException e) {
                throw new AssertionError(e);
            }
        });
        env.rawset("request", (JavaFunction)(f, n) -> {
            f.push(receive((KahluaTable)f.get(0)));
            return 1;
        });
        env.rawset("execute", (JavaFunction)(f, n) -> {
            WireAction act = (WireAction)((KahluaTable)f.get(0)).rawget("netAction");
            f.push(act.finish(n > 1 && Boolean.TRUE.equals(f.get(1))));
            return 1;
        });
        env.rawset("deliver", (JavaFunction)(f, n) -> {
            f.push((double)deliver());
            return 1;
        });
        env.rawset("syncNative", (JavaFunction)(f, n) -> {
            check(active == server && n == 2 && (f.get(0) == players[0] || f.get(0) == players[1]),
                    "native metadata sender");
            INetworkPacket pk = packet("syncNative");
            pk.setData(f.get(1));
            pk.write(new ByteBufferWriter(buffer.clear()));
            outgoing.add(new Packet("syncNative", -1, Arrays.copyOf(buffer.array(), buffer.position())));
            return 0;
        });
        env.rawset("syncHandWeaponFields", (JavaFunction)(f, n) -> {
            check(active == server && n == 2 && f.get(1) instanceof HandWeapon, "weapon field sender");
            int target = f.get(0) == players[0] ? 0 : 1;
            check(f.get(0) == players[target], "weapon owner");
            var pk = packet("weapon");
            pk.setData(f.get(0), f.get(1));
            pk.write(new ByteBufferWriter(buffer.clear()));
            outgoing.add(new Packet("weapon", target, Arrays.copyOf(buffer.array(), buffer.position())));
            return 0;
        });
        serverLua.env.rawset("syncHandWeaponFields", env.rawget("syncHandWeaponFields"));
        for (String name : List.of("sendReplaceItemInContainer", "sendRemoveItemFromContainer",
                "sendAddItemToContainer", "sendRemoveItemsFromContainer", "sendAddItemsToContainer")) {
            check(env.rawget(name) != null, "B42 missing " + name);
            JavaFunction capture = (f, n) -> send(name, f, n);
            env.rawset(name, capture);
            serverLua.env.rawset(name, capture);
        }
    }

    static void run(String name, String src) throws Exception {
        var stream = new ByteArrayInputStream(src.getBytes(StandardCharsets.UTF_8));
        var origin = new ChunkOrigin(name, name, null); // stock vs replaced UI callbacks
        Object[] result = LuaManager.thread.pcall(LuaCompiler.loadis(stream, name, LuaManager.env, origin), new Object[0]);
        if (!Boolean.TRUE.equals(result[0])) {
            throw new AssertionError(name + " " + Arrays.toString(result),
                    result.length > 3 && result[3] instanceof Throwable err ? err : null);
        }
    }

    public static void main(String[] args) throws Exception {
        zombie.core.Core.debug = Boolean.getBoolean("knox.nested.debug");
        boolean stress = Boolean.getBoolean("knox.nested.stress");
        Path game = Path.of(args[0], "media/lua");
        Path root = Path.of(args[1]);
        Path mod = root.resolve("42/media/lua");
        expose(serverLua);
        expose(clientLua);
        setup();
        bridge();
        var shared = List.of(game.resolve("shared/ISBaseObject.lua"), game.resolve("shared/luautils.lua"),
                game.resolve("shared/TimedActions/ISBaseTimedAction.lua"),
                game.resolve("shared/TimedActions/ISTransferAction.lua"),
                game.resolve("shared/TimedActions/ISDropVehicleItemAction.lua"),
                game.resolve("shared/TimedActions/ISWearClothing.lua"),
                game.resolve("shared/TimedActions/ISEquipWeaponAction.lua"),
                game.resolve("shared/TimedActions/ISUnequipAction.lua"),
                game.resolve("shared/TimedActions/ISUpgradeWeapon.lua"),
                game.resolve("shared/TimedActions/ISRemoveWeaponUpgrade.lua"),
                mod.resolve("shared/Knox/KnoxSort.lua"), mod.resolve("shared/Knox/KnoxNet.lua"),
                mod.resolve("shared/Knox/KnoxGrid.lua"),
                mod.resolve("shared/Knox/KnoxNestedFloor.lua"),
                mod.resolve("shared/Knox/KnoxNestedTransfer.lua"), mod.resolve("shared/Knox/KnoxAlarm.lua"),
                mod.resolve("shared/Knox/KnoxWeaponParts.lua"));
        serverLua.use();
        run("server", "require=function() end; KnoxFootprint={}");
        for (Path file : shared) {
            if (file.endsWith("KnoxWeaponParts.lua"))
                run("weapon_upgrade_pre.lua", Files.readString(root.resolve("tools/net/weapon_upgrade_pre.lua")));
            run(file.getFileName().toString(), Files.readString(file));
        }
        run("server", "assert(isServer() and not ISInventoryTransferAction and KnoxNestedTransfer.complete)");
        var remove = (KahluaTable)serverLua.env.rawget("ISRemoveWeaponUpgrade");
        var complete = remove.rawget("complete");
        run("weapon reload", Files.readString(mod.resolve("shared/Knox/KnoxWeaponParts.lua")));
        check(complete == remove.rawget("complete") && remove.rawget("knoxCheckChoke") != null, "duplicate removal hook");
        run("weapon late hook", "checkRemovalResult()");
        complete = remove.rawget("complete");
        run("weapon reload", Files.readString(mod.resolve("shared/Knox/KnoxWeaponParts.lua")));
        check(complete == remove.rawget("complete"), "overwrote a later removal hook");
        a.use();
        clientLua.use();
        run("client", Files.readString(root.resolve("tools/net/nested_pre.lua")));
        for (Path file : shared) run(file.toString(), Files.readString(file));
        check(((KahluaTable)env.rawget("ISRemoveWeaponUpgrade")).rawget("knoxCheckChoke") == null, "client removal hook");
        for (Path file : List.of(game.resolve("client/TimedActions/ISInventoryTransferAction.lua"),
                game.resolve("shared/TimedActions/ISInventoryTransferUtil.lua"),
                game.resolve("client/TimedActions/ISTimedActionQueue.lua"),
                mod.resolve("client/Knox/KnoxNestedClient.lua"), mod.resolve("client/Knox/KnoxLoad.lua"),
                mod.resolve("client/Knox/KnoxSelect.lua"), mod.resolve("client/Knox/KnoxDrag.lua"),
                mod.resolve("client/Knox/KnoxEquipment.lua"), mod.resolve("client/Knox/KnoxActions.lua"),
                mod.resolve("client/Knox/KnoxContainerWindow.lua"))) {
            run(file.getFileName().toString(), Files.readString(file));
        }
        server.use();
        if (stress) run("nested_stress.lua", Files.readString(root.resolve("tools/net/nested_stress.lua")));
        run("nested.lua", Files.readString(root.resolve("tools/net/nested.lua")));
        run("device_wire.lua", Files.readString(root.resolve("tools/audit/device_wire.lua")));
        run("large.lua", Files.readString(root.resolve("tools/net/large.lua")));
        if (VehicleManager.instance == null) VehicleManager.instance = new VehicleManager();
        for (World w : List.of(server, a, b)) w.roots = new OtherRoots(w);
        a.use();
        a.roots.linkChecks();
        server.use();
        run("floor_order.lua", "local function loadOrder()\n" + Files.readString(mod.resolve("client/Knox/KnoxOrder.lua"))
                + "\nend\n" + Files.readString(root.resolve("tools/net/floor_order.lua")));
        server.use();
        run("nested_roots.lua", Files.readString(root.resolve("tools/net/nested_roots.lua")));
        server.use();
        run("body_weapon.lua", Files.readString(root.resolve("tools/net/body_weapon.lua")));
        run("body_alarm.lua", Files.readString(root.resolve("tools/net/body_alarm.lua")));
        server.use();
        serverLua.use();
        worldPackets();
        run("drop rotation", "ZombRand = function() return 0 end");
        for (World w : List.of(server, a, b)) {
            for (int x = 2; x <= 3; x++) {
                var sq = new IsoGridSquare(null, null, x, 0, 0);
                sq.setSolidFloor(true);
                sq.setSolidFloorCached(true);
                w.chunk.setSquare(x, 0, 0, sq);
            }
        }
        server.roots.seat(players[0]);
        a.roots.seat(a.owner);
        server.use();
        clientLua.use();
        zombie.Lua.LuaEventManager.AddEvent("OnObjectAdded");
        zombie.Lua.LuaEventManager.AddEvent("OnTick");
        env.rawset("driveForDrop", (JavaFunction)(f, n) -> {
            driveForDrop(((Double)f.get(0)).intValue());
            return 0;
        });
        run("nested_floor.lua", Files.readString(root.resolve("tools/net/nested_floor.lua")));
        run("nested_vehicle.lua", Files.readString(root.resolve("tools/net/nested_vehicle.lua")));
        for (Path file : List.of(game.resolve("client/ISUI/ISCraftingUI.lua"),
                game.resolve("shared/TimedActions/ISReadABook.lua"),
                game.resolve("shared/TimedActions/ISEatFoodAction.lua"),
                game.resolve("shared/TimedActions/ISDropWorldItemAction.lua"),
                game.resolve("shared/TimedActions/ISWashClothing.lua"),
                game.resolve("shared/Entity/TimedActions/ISHandcraftAction.lua"),
                mod.resolve("client/Knox/KnoxHome.lua"))) {
            run(file.getFileName().toString(), Files.readString(file));
        }
        run("nested_home.lua", Files.readString(root.resolve("tools/net/nested_home.lua")));
        run("weapon_spread.lua", Files.readString(root.resolve("tools/net/weapon_spread.lua")));
        // The real B42 inventory and menu callbacks, without rendering.
        run("drop UI", """
                useWorld("A")
                getModFileReader = nil
                getCore = function() return {isTutorial = function() return false end,
                    getGoodHighlitedColor = function() return {} end} end
                UIFont, ISToolTip = {Small = 1}, ISPanel
                getTextManager = function() return {getFontHeight = function() return 12 end} end
                ISHotbar, ISEquippedItem, JoypadState = {}, {}, {players = {}}
                Events.OnKeyStartPressed = {Add = function() end}
                KnoxTheme.on = function() return true end
                """);
        for (Path file : List.of(game.resolve("client/ISUI/ISContextMenu.lua"),
                game.resolve("client/ISUI/ISInventoryPane.lua"), game.resolve("client/ISUI/ISInventoryPaneContextMenu.lua"),
                mod.resolve("client/Knox/KnoxContextMenu.lua"), mod.resolve("client/Knox/KnoxHotbar.lua"))) {
            run(file.toString(), Files.readString(file));
        }
        // B42 puts equipment and the timed action reply on different channels.
        // Delay just the Equip or SyncClothing packet until the test unpacks it.
        var oldEquip = serverLua.env.rawget("sendEquip");
        var hands = new ArrayList<byte[]>();
        serverLua.env.rawset("sendEquip", (JavaFunction)(f, n) -> {
            check(active == server && f.get(0) == players[0] && hands.isEmpty(), "release sender");
            INetworkPacket packet = env.rawget("delayCoat") == null ? new EquipPacket() : new SyncClothingPacket();
            packet.setData(players[0]);
            packet.write(new ByteBufferWriter(buffer.clear()));
            hands.add(Arrays.copyOf(buffer.array(), buffer.position()));
            return 0;
        });
        env.rawset("receiveEquip", (JavaFunction)(f, n) -> {
            check(active == a, "release receiver");
            var input = ByteBuffer.wrap(hands.removeFirst());
            INetworkPacket packet = env.rawget("delayCoat") == null ? new EquipPacket() : new SyncClothingPacket();
            packet.parse(new ByteBufferReader(input), null);
            if (packet instanceof SyncClothingPacket) packet.processClient(null);
            check(!input.hasRemaining(), "release packet");
            return 0;
        });
        run("door_shortcuts.lua", Files.readString(root.resolve("tools/net/door_shortcuts.lua")));
        check(hands.isEmpty(), "pending release");
        serverLua.env.rawset("sendEquip", oldEquip);
        env.rawset("receiveEquip", null);
        run("home_actions.lua", Files.readString(root.resolve("tools/net/home_actions.lua")));
        System.out.println(env.rawget("largeStats"));
        check(outgoing.isEmpty() && env.rawget("verified") instanceof Double, "incomplete run");
        if (stress) {
            check(env.rawget("stressStats") instanceof String, "incomplete stress run");
            System.out.println("nested stress: " + env.rawget("stressStats"));
        }
        System.out.println("nested: " + ((Double)env.rawget("verified")).intValue() + " pass, 0 fail (" +
                checks + " fixture and wire assertions)");
    }
}
