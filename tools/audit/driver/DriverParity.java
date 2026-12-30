import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import org.joml.Vector3f;
import zombie.iso.IsoGridSquare;
import zombie.iso.SpriteDetails.IsoFlagType;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.BaseVehicle;
import zombie.vehicles.VehicleManager;
import zombie.vehicles.VehiclePart;

/** B42.23, author's audit 2026-12-30. Same door as ISDropVehicleItemAction,
 * including the tile boundary and movement. Reuse the isolated net fixture. */
public class DriverParity extends NestedWire {
    private static int passed;

    private static void test(String label, String lua) throws Exception {
        run(label, lua);
        passed++;
    }

    private static void align(float x, float y) {
        var car = server.roots.car;
        var p = players[0];
        car.jniTransform.origin.set(x, 0f, y);
        car.setX(x);
        car.setY(y);
        car.setCurrent(cell.getGridSquare((int)x, (int)y, 0));
        car.setSquare(cell.getGridSquare((int)x, (int)y, 0));
        // BaseVehicle.update places the character at the seat, not the car centre.
        var pos = car.getPassengerWorldPos(0, new Vector3f());
        var sq = cell.getGridSquare((int)pos.x, (int)pos.y, (int)pos.z);
        p.setX(pos.x);
        p.setY(pos.y);
        p.setZ(pos.z);
        p.setCurrentSquare(sq);
        p.setCurrent(sq);
    }

    public static void main(String[] args) throws Exception {
        var game = Path.of(args[0], "media/lua/shared");
        var mod = Path.of(args[1], "42/media/lua/shared/Knox");
        expose(serverLua);
        expose(clientLua);
        setup();
        bridge();
        if (VehicleManager.instance == null) VehicleManager.instance = new VehicleManager();
        server.roots = new OtherRoots(server);
        server.roots.seat(players[0]);
        for (int i = 0; i < 7; i++) for (int j = 0; j < 5; j++) {
            if (i < 2 && j == 0) continue;
            var sq = new IsoGridSquare(null, null, i, j, 0);
            server.chunk.setSquare(i, j, 0, sq);
            sq.setSolidFloor(true);
            sq.setSolidFloorCached(true);
        }
        // media/scripts/generated/vehicles/vehicle_car_luxury.txt, model,
        // passenger FrontRight, area SeatFrontRight. VehicleScript scales both.
        var car = server.roots.car;
        var script = car.getScript();
        var area = script.getAreaById("SeatFrontRight");
        var model = new VehicleScript.Model();
        model.scale = 1.82f;
        model.offset.set(0, .3022f * model.scale, 0);
        field(VehicleScript.class, script, "models", new ArrayList<>(List.of(model)));
        area.x = -.7363f * model.scale;
        area.y = -.1484f * model.scale;
        area.w = area.h = .4725f * model.scale;
        var offset = new Vector3f(-.1813f, -.1319f, -.1319f).mul(model.scale);
        check(car.setPassenger(0, players[0], offset), "passenger");
        players[0].setVehicle(car);
        car.getPassengerDoor(0).getDoor().setOpen(true);
        server.use();
        serverLua.use();
        worldPackets();
        for (String name : List.of("car", "trunk", "spawn", "player0")) serverLua.env.rawset(name, env.rawget(name));
        run("base", "require=function() end");
        for (var f : List.of(game.resolve("ISBaseObject.lua"), game.resolve("luautils.lua"),
                game.resolve("TimedActions/ISBaseTimedAction.lua"), game.resolve("TimedActions/ISTransferAction.lua"),
                game.resolve("TimedActions/ISDropVehicleItemAction.lua"), mod.resolve("KnoxNestedFloor.lua"),
                mod.resolve("KnoxNestedTransfer.lua"))) run(f.getFileName().toString(), Files.readString(f));
        run("setup", """
            outer = spawn(trunk, "Bag", 52400):getInventory()
            nested = spawn(outer, "Bag", 52401):getInventory()
            vanilla = {character=player0, item=spawn(player0:getInventory(), "Hammer", 52403), vehicle=car,
                area="SeatFrontRight", getJobDelta=function() return 0 end}
            function begin(id)
                hammer = nested:getItemWithID(id) or spawn(nested, "Hammer", id)
                action = {character=player0, fromRoot=trunk, toRoot=trunk,
                    request={from={52400,52401}, to={}, ids={id}, kind=hammer:getFullType(), floor="door"}}
                KnoxNestedTransfer.getDuration(action)
                assert(action.checked, "valid drop rejected")
                ISDropVehicleItemAction.update(vanilla)
                assert(ISDropVehicleItemAction.isValid(vanilla) and action.checked.floor.square == vanilla.dropSquare)
            end
            function reject()
                assert(not KnoxNestedTransfer.complete(action))
                assert(nested:getItemWithID(hammer:getID()) == hammer and not hammer:getWorldItem())
            end
            function finish(x)
                ISDropVehicleItemAction.update(vanilla)
                assert(vanilla.dropSquare:getX() == x and ISDropVehicleItemAction.isValid(vanilla))
                assert(KnoxNestedTransfer.complete(action) and hammer:getWorldItem():getSquare() == vanilla.dropSquare)
                assert(KnoxNestedFloor.arrived(player0, action.request) == hammer)
                assert(not nested:containsID(hammer:getID()) and not KnoxNestedTransfer.complete(action))
            end
            """);

        // The depth along the other axis is 0.03 tiles. Straddle a row
        // boundary and close each possible crossing in turn.
        align(3.335f, 1.255f);
        for (int row = 0; row <= 1; row++) {
            run("diagonal", "begin(52402); assert(player0:getCurrentSquare():getY()==1 and vanilla.dropSquare:getY()==0)");
            var mid = cell.getGridSquare(2, row, 0);
            mid.setSolidFloor(false);
            test("diagonal blocked " + row, "reject()");
            mid.setSolidFloor(true);
        }
        align(3.335f, .65f);
        test("outside ordinary reach", """
            begin(52402)
            assert(player0:getCurrentSquare():getX() == 3 and vanilla.dropSquare:getX() == 1)
            assert(not KnoxNestedTransfer.reachable(player0, vanilla.dropSquare))
            """);
        for (int i : new int[]{2, 3}) {
            for (var flag : List.of(IsoFlagType.collideW, IsoFlagType.windowW)) {
                run("clear", "begin(52402)");
                var props = cell.getGridSquare(i, 0, 0).getProperties();
                props.set(flag);
                test("barrier " + i + " " + flag, "reject()");
                props.unset(flag);
            }
        }
        for (int i : new int[]{1, 2}) {
            run("clear", "begin(52402)");
            var sq = cell.getGridSquare(i, 0, 0);
            sq.setSolidFloor(false);
            test("missing floor " + i, "reject()");
            sq.setSolidFloor(true);
            test("protected tile " + i, """
                begin(52402)
                local was = SafeHouse
                SafeHouse = {isSafehouseAllowLoot=function(sq) return sq:getX() ~= %d end}
                reject()
                SafeHouse = was
                """.formatted(i));
        }
        var panel = car.getPassengerDoor(0);
        var original = panel.getDoor();
        run("clear", "begin(52402)");
        field(VehiclePart.class, panel, "door", null);
        test("removed door", "reject()");
        field(VehiclePart.class, panel, "door", original);
        var wp = panel.getChildWindow();
        var window = wp.getWindow();
        run("clear", "begin(52402)");
        field(VehiclePart.class, wp, "window", null);
        test("removed window", "reject()");
        field(VehiclePart.class, wp, "window", window);
        // Two seats using the very same door must still be distinct.
        var next = new VehicleScript.Passenger();
        next.door = script.getPassenger(0).door;
        field(VehicleScript.class, script, "passengers", new ArrayList<>(List.of(script.getPassenger(0), next)));
        field(BaseVehicle.class, car, "passengers", new BaseVehicle.Passenger[]{car.getPassenger(0), new BaseVehicle.Passenger()});
        run("clear", "begin(52402)");
        check(car.clearPassenger(0) && car.setPassenger(1, players[0], offset), "seat change");
        test("same door, new seat", "assert(car:getSeat(player0)==1 and car:getPassengerDoor(1)==car:getPassengerDoor(0)); reject()");
        check(car.clearPassenger(1) && car.setPassenger(0, players[0], offset), "seat return");
        test("boundary drop", "begin(52402); finish(1)");
        test("became full", """
            begin(52404)
            getServerOptions():putOption("ItemNumbersLimitPerContainer", "1")
            reject()
            getServerOptions():putOption("ItemNumbersLimitPerContainer", "0")
            """);
        test("became too heavy", """
            begin(52404)
            local old = vanilla.dropSquare:getWorldObjects():get(0):getItem()
            old:setActualWeight(50)
            assert(vanilla.dropSquare:getTotalWeightOfItemsOnFloor() >= 50)
            reject()
            """);
        align(3.65f, .65f);
        run("moving", "begin(52404); assert(vanilla.dropSquare:getX()==2)");
        align(4.65f, .65f);
        test("moving drop", "finish(3)");
        System.out.println("driver geometry: " + passed + " pass, 0 fail");
    }
}
