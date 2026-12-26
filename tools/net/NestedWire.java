import java.io.ByteArrayInputStream;
import java.lang.reflect.Proxy;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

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
import zombie.iso.*;
import zombie.network.*;
import zombie.network.packets.*;
import zombie.scripting.objects.Item;
import zombie.scripting.objects.ItemBodyLocation;
import zombie.scripting.objects.ItemTag;
import zombie.scripting.objects.ItemType;
import zombie.scripting.objects.ScriptModule;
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
        Registry() {
            ScriptModule m = new ScriptModule();
            m.name = "Base";
            zombie.scripting.ScriptManager.instance.moduleMap.put(m.name, m);
            for (String name : List.of("Bag", "Toolbox", "Nails", "Hammer", "Snack", "Bottle", "Pistol", "Coat")) {
                Item script = new Item();
                script.setModule(m);
                script.setName(name);
                script.setRegistry_id((short)(itemIdToInfoMap.size() + 1));
                script.setDisplayName(name);
                script.setItemType(switch (name) {
                    case "Bag", "Toolbox" -> ItemType.CONTAINER;
                    case "Snack" -> ItemType.FOOD;
                    case "Bottle" -> ItemType.DRAINABLE;
                    case "Pistol" -> ItemType.WEAPON;
                    case "Coat" -> ItemType.CLOTHING;
                    default -> ItemType.NORMAL;
                });
                if (name.equals("Coat")) script.setBodyLocation(ItemBodyLocation.JACKET);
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
                HumanVisual.class, Food.class, DrainableComboItem.class, HandWeapon.class, Clothing.class,
                InventoryContainer.class, Refused.class, zombie.characters.IsoGameCharacter.class, IsoMovingObject.class,
                IsoPlayer.class, zombie.iso.areas.SafeHouse.class, ServerOptions.class,
                zombie.scripting.objects.CharacterTrait.class, zombie.scripting.objects.MoodleType.class,
                zombie.characters.Moodles.Moodles.class, zombie.characters.BodyDamage.BodyDamage.class,
                zombie.characters.BodyDamage.BodyPart.class, zombie.characters.BodyDamage.BodyPartType.class,
                zombie.characters.DummyCharacterSoundEmitter.class, zombie.characters.BodyDamage.Metabolics.class,
                zombie.iso.objects.IsoThumpable.class, IsoCell.class, java.util.ArrayList.class, java.util.List.class)) {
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

    static KahluaTable receive(KahluaTable action) {
        World sender = active;
        check(sender.owner != null, "request needs a client");
        String kind = action.getString("Type");
        boolean wear = "ISWearClothing".equals(kind);
        check(wear || "KnoxNestedTransfer".equals(kind), "unexpected action");
        var driver = new zombie.characters.CharacterTimedActions.LuaTimedActionNew(action, sender.owner);
        try {
            var sync = driver.getClass().getDeclaredField("useCustomRemoteTimedActionSync");
            sync.setAccessible(true);
            check(!sync.getBoolean(driver) && !driver.loopAction && (wear || driver.getTime() == -1),
                    "engine did not select a server timed action");
        } catch (ReflectiveOperationException e) {
            throw new AssertionError(e);
        }
        NetTimedAction client = new NetTimedAction();
        client.set(sender.owner, action);
        client.write(new ByteBufferWriter(buffer.clear()));
        server.use();
        IsoPlayer actor = players[sender.index];
        IConnection con = (IConnection)Proxy.newProxyInstance(IConnection.class.getClassLoader(),
                new Class[]{IConnection.class}, (proxy, method, args) -> {
                    if (method.getName().equals("getPlayerAt")) return (int)args[0] == 0 ? actor : null;
                    throw new AssertionError(method.getName());
                });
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

    record Packet(String kind, int owner, byte[] bytes) {}

    static INetworkPacket packet(String kind) {
        return switch (kind) {
            case "sendReplaceItemInContainer" -> new ReplaceInventoryItemInContainerPacket();
            case "sendRemoveItemFromContainer", "sendRemoveItemsFromContainer" -> new RemoveInventoryItemFromContainerPacket();
            case "sendAddItemToContainer", "sendAddItemsToContainer" -> new AddInventoryItemToContainerPacket();
            default -> throw new AssertionError(kind);
        };
    }

    static int send(String name, LuaCallFrame f, int n) {
        check(active == server, "only the server publishes");
        ItemContainer c = (ItemContainer) f.get(0);
        int target = c.getCharacter() == null ? -1 : (c.getCharacter() == players[0] ? 0 : 1);
        check(target >= 0 || c == server.shelf || c == server.drawer || c == server.cabinet,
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

    static int deliver() {
        int count = outgoing.size();
        for (World client : List.of(a, b)) {
            client.use();
            for (Packet p : outgoing) {
                if (p.owner >= 0 && p.owner != client.index) continue;
                INetworkPacket recv = packet(p.kind);
                ByteBuffer data = ByteBuffer.wrap(p.bytes);
                recv.parse(new ByteBufferReader(data), null);
                check(!data.hasRemaining(), "trailing bytes in " + p.kind);
                recv.processClient(null);
            }
        }
        outgoing.clear();
        server.use();
        return count;
    }

    static void bridge() {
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
        Object[] result = LuaManager.thread.pcall(LuaCompiler.loadis(stream, name, LuaManager.env), new Object[0]);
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
                game.resolve("shared/TimedActions/ISWearClothing.lua"),
                mod.resolve("shared/Knox/KnoxNet.lua"), mod.resolve("shared/Knox/KnoxGrid.lua"),
                mod.resolve("shared/Knox/KnoxNestedTransfer.lua"));
        serverLua.use();
        run("server", "require=function() end; KnoxFootprint={}");
        for (Path file : shared) run(file.getFileName().toString(), Files.readString(file));
        run("server", "assert(isServer() and not ISInventoryTransferAction and KnoxNestedTransfer.complete)");
        a.use();
        clientLua.use();
        run("client", Files.readString(root.resolve("tools/net/nested_pre.lua")));
        for (Path file : shared) run(file.getFileName().toString(), Files.readString(file));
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
        check(outgoing.isEmpty() && env.rawget("verified") instanceof Double, "incomplete run");
        if (stress) {
            check(env.rawget("stressStats") instanceof String, "incomplete stress run");
            System.out.println("nested stress: " + env.rawget("stressStats"));
        }
        System.out.println("nested: " + ((Double)env.rawget("verified")).intValue() + " pass, 0 fail (" +
                checks + " fixture and wire assertions)");
    }
}
