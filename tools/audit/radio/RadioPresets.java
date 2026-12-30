import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoPlayer;
import zombie.core.network.ByteBufferReader;
import zombie.core.network.ByteBufferWriter;
import zombie.inventory.types.Radio;
import zombie.iso.objects.IsoWaveSignal;
import zombie.network.GameClient;
import zombie.network.GameServer;
import zombie.radio.devices.*;
import zombie.scripting.objects.VehicleScript;
import zombie.vehicles.VehicleManager;
import zombie.vehicles.VehiclePart;

/** B42.23, author's audit 2026-12-30. Independent sets, two local
 * clients, real packet serialization. No audio, network or save. */
public class RadioPresets extends NestedWire {
    static void init(DeviceData d) {
        d.setMinChannelRange(88000);
        d.setMaxChannelRange(108000);
        d.setChannelRaw(92000);
        d.setDeviceVolumeRaw(.4f);
        d.setTurnedOnRaw(false);
        var dp = d.getDevicePresets();
        dp.clearPresets();
        dp.addPreset("One", 90000);
        dp.addPreset("Two", 95000);
    }

    static void devices(String where, World w, IsoPlayer p) throws Exception {
        server.use();
        w.roots = new OtherRoots(w);
        var iso = new IsoWaveSignal(cell);
        iso.setSquare(w.adjacent);
        w.adjacent.getObjects().add(iso);
        iso.setDeviceData(new DeviceData(iso));
        init(iso.getDeviceData());
        var portable = new Radio("Base", "Walkie", "WalkieTalkie2", "Item_Walkie");
        portable.setID(-39280394);
        p.getInventory().getItems().add(portable);
        portable.setContainer(p.getInventory());
        field(IsoGameCharacter.class, p, "primaryHandItem", portable);
        init(portable.getDeviceData());
        var part = new VehiclePart(w.roots.car);
        var def = new VehicleScript.Part();
        def.id = "Radio";
        part.setScriptPart(def);
        var it = new Radio("Base", "Car", "RadioRed", "Item_Radio");
        it.setID(591229114);
        field(VehiclePart.class, part, "item", it);
        w.roots.car.getParts().add(part);
        part.setDeviceData(new DeviceData(part));
        init(part.getDeviceData());
        env.rawset("unit"+where, iso);
        env.rawset("walkie"+where, portable);
        env.rawset("dash"+where, part);
        w.roots.seat(p);
    }

    static void vanilla() throws Exception {
        var d = new DeviceData();
        init(d);
        GameServer.server = false;
        GameClient.client = true;
        var writer = new ByteBufferWriter(buffer.clear());
        writer.putShort(5);
        writer.putInt(1);
        writer.putUTF("Two");
        writer.putInt(95000);
        d.receiveDeviceDataStatePacket(new ByteBufferReader(buffer.flip()), null);
        var ps = d.getDevicePresets().getPresets();
        check(!buffer.hasRemaining() && ps.size()==2 && ps.get(0).getFrequency()==ps.get(1).getFrequency(),
              "B42 has changed its short-list reader. Check if the workaround is still needed.");
    }

    public static void main(String[] args) throws Exception {
        zombie.core.Core.debug = Boolean.getBoolean("knox.nested.debug");
        Path root=Path.of(args[1]), lua=root.resolve("42/media/lua");
        expose(clientLua);
        for (var type : List.of(DeviceData.class, DevicePresets.class, PresetEntry.class, Radio.class, IsoWaveSignal.class)) {
            var exp=clientLua.exp;
            exp.typeMap.put(type.getSimpleName(),type);
            exp.setExposed(type);
            exp.exposeLikeJava(type,env);
        }
        setup();
        bridge();
        vanilla();
        if (VehicleManager.instance == null) VehicleManager.instance = new VehicleManager();
        devices("S", server, players[0]);
        devices("A", a, a.owner);
        devices("B", b, b.owner);
        server.use();
        run("before", """
            require=function() end
            KnoxWindowDrag={install=function() end}
            ISPanel={derive=function() return {} end}
            KnoxTheme={on=function() return true end}
            Events=nil
            """);
        for (String file : List.of("shared/Knox/KnoxNet.lua", "shared/Knox/KnoxCommandOrder.lua",
                "shared/Knox/KnoxRadioPresets.lua", "client/Knox/KnoxRadioWindow.lua")) {
            run(file,Files.readString(lua.resolve(file)));
        }
        // One independent revision history per receiving client.
        run("A", "clientA=KnoxRadioPresets; KnoxRadioPresets=nil");
        run("radio B",Files.readString(lua.resolve("shared/Knox/KnoxRadioPresets.lua")));
        run("B", "clientB=KnoxRadioPresets; KnoxRadioPresets=nil");
        run("radio S",Files.readString(lua.resolve("shared/Knox/KnoxRadioPresets.lua")));
        run("S", "dedicated=KnoxRadioPresets");
        run("presets.lua", Files.readString(root.resolve("tools/audit/radio/presets.lua")));
        saved(((IsoWaveSignal)env.rawget("unitS")).getDeviceData(), 95000);
        saved(((VehiclePart)env.rawget("dashS")).getDeviceData(), 92000);
        saved(((Radio)env.rawget("walkieS")).getDeviceData(), 90000);
        System.out.println("radio presets: " + ((Number)env.rawget("passed")).intValue() + " pass, 0 fail");
    }

    private static void saved(DeviceData d, int hz) throws Exception {
        d.save(buffer.clear(), false);
        var copy = new DeviceData();
        copy.load(buffer.flip(), zombie.iso.IsoWorld.getWorldVersion(), false);
        var list = copy.getDevicePresets().getPresets();
        check(!buffer.hasRemaining() && list.size()==1 && list.get(0).getFrequency()==hz, "saved list "+hz);
    }
}
