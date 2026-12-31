package knox.java;

import java.util.Locale;

import org.joml.Matrix4f;
import org.joml.Vector3f;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.asset.AssetPath;
import zombie.core.skinnedmodel.ModelManager;
import zombie.core.skinnedmodel.model.MeshAssetManager;
import zombie.core.skinnedmodel.model.Model;
import zombie.core.skinnedmodel.model.ModelMesh;
import zombie.scripting.ScriptManager;
import zombie.scripting.objects.ModelScript;

/**
 * Exact bounds of item models for the Knox inspect window.
 *
 * The game's UI3DScene draws a model with
 *   objectTransform * transpose(mesh.transform) * scale(modelScript.scale)
 * (UI3DScene.ModelRenderData.initModel, without the world attachment), so the
 * mesh's own bounds (ModelMesh.minXyz / maxXyz) pushed through the last two
 * give the model's box in the scene object's space - what the window needs to
 * center it and fit it to the view.
 */
public class KnoxModels {

    /**
     * Box of a model script's model in scene object space, as
     * "minX,minY,minZ,maxX,maxY,maxZ"; nil while the model is still loading
     * (call again next frame) or when it is unknown.
     */
    @LuaMethod(name = "knoxModelBounds", global = true)
    public static String knoxModelBounds(String modelScriptName) {
        if (modelScriptName == null) return null;
        ModelScript script = ScriptManager.instance.getModelScript(modelScriptName);
        if (script == null) return null;
        Model model = ModelManager.instance.getLoadedModel(modelScriptName);
        if (model == null || !model.isReady()) return null;
        ModelMesh mesh = model.mesh;
        if (mesh == null || !mesh.isReady()) return null;
        Vector3f lo = mesh.minXyz;
        Vector3f hi = mesh.maxXyz;
        if (lo.equals(hi)) return null;

        Matrix4f m = new Matrix4f();
        if (mesh.transform != null) {
            m.set(mesh.transform);
            m.transpose();
        }
        if (script.scale != 1.0f) m.scale(script.scale);

        float[] min = {Float.MAX_VALUE, Float.MAX_VALUE, Float.MAX_VALUE};
        float[] max = {-Float.MAX_VALUE, -Float.MAX_VALUE, -Float.MAX_VALUE};
        Vector3f p = new Vector3f();
        for (int i = 0; i < 8; i++) {
            p.set((i & 1) == 0 ? lo.x : hi.x, (i & 2) == 0 ? lo.y : hi.y, (i & 4) == 0 ? lo.z : hi.z);
            m.transformPosition(p);
            min[0] = Math.min(min[0], p.x); max[0] = Math.max(max[0], p.x);
            min[1] = Math.min(min[1], p.y); max[1] = Math.max(max[1], p.y);
            min[2] = Math.min(min[2], p.z); max[2] = Math.max(max[2], p.z);
        }
        return String.format(Locale.ROOT, "%.6f,%.6f,%.6f,%.6f,%.6f,%.6f",
            min[0], min[1], min[2], max[0], max[1], max[2]);
    }

    /**
     * Size of a static model script's model, for measuring every item of the game
     * (the DEV panel's "Measure items": item footprints are worked out from real
     * sizes). Only the mesh is asked for - no texture, no shader - with the very
     * parameters the game loads a static model's mesh with, so the cached mesh is
     * the one the game would have made itself.
     *
     * "dx,dy,dz,scale": the box's sides after the mesh's own transform and the
     * script's scale; "loading": asked for, not read yet (call again);
     * nil: no such script, not a static model, or the mesh failed to load.
     */
    @LuaMethod(name = "knoxMeasureModel", global = true)
    public static String knoxMeasureModel(String modelScriptName) {
        if (modelScriptName == null) return null;
        try {
            ModelScript script = ScriptManager.instance.getModelScript(modelScriptName);
            if (script == null || !script.isStatic) return null;
            String meshName = script.getMeshName();
            if (meshName == null || meshName.isEmpty()) return null;
            ModelMesh.MeshAssetParams params = new ModelMesh.MeshAssetParams();
            params.isStatic = true;
            params.animationsMesh = null;
            params.postProcess = script.postProcess;
            ModelMesh mesh = (ModelMesh) MeshAssetManager.instance.load(new AssetPath(meshName), params);
            if (mesh == null || mesh.isFailure()) return null;
            if (!mesh.isReady()) return "loading";
            Vector3f lo = mesh.minXyz;
            Vector3f hi = mesh.maxXyz;
            if (lo.equals(hi)) return null;
            Matrix4f m = new Matrix4f();
            if (mesh.transform != null) {
                m.set(mesh.transform);
                m.transpose();
            }
            float[] min = {Float.MAX_VALUE, Float.MAX_VALUE, Float.MAX_VALUE};
            float[] max = {-Float.MAX_VALUE, -Float.MAX_VALUE, -Float.MAX_VALUE};
            Vector3f p = new Vector3f();
            for (int i = 0; i < 8; i++) {
                p.set((i & 1) == 0 ? lo.x : hi.x, (i & 2) == 0 ? lo.y : hi.y, (i & 4) == 0 ? lo.z : hi.z);
                m.transformPosition(p);
                min[0] = Math.min(min[0], p.x); max[0] = Math.max(max[0], p.x);
                min[1] = Math.min(min[1], p.y); max[1] = Math.max(max[1], p.y);
                min[2] = Math.min(min[2], p.z); max[2] = Math.max(max[2], p.z);
            }
            float s = script.scale;
            return String.format(Locale.ROOT, "%.5f,%.5f,%.5f,%.4f",
                (max[0] - min[0]) * s, (max[1] - min[1]) * s, (max[2] - min[2]) * s, s);
        } catch (RuntimeException | LinkageError e) {
            return null;
        }
    }

    /** Version of the Java part, for the Lua side to check it is loaded. */
    @LuaMethod(name = "knoxJavaVersion", global = true)
    public static String knoxJavaVersion() {
        return "275";   // Keep Viewpoint's between-tick frames during inspection (author, 2026-12-31)
                        // 270: limit close-up inspection in first person
                        // 269: floor the inspection size in third person only
                        // 268: adaptive inspection resolution and large Fira glyphs
                        // 267: reserve inspection draw slots on the correct list
                        // 266: turn the inspection towards the camera
                        // 265: keep the inspection visible over world geometry
                        // 264: project the inspection panel into Viewpoint's world
                        // 263: check personal locks throughout mixed stacks
                        // 259: DEV menu ordering on B42.23
                        // 256: group plain items on opening, reuse the bar texture decoder
                        // 255: keep worn clocks and choke spread, isolate cached panels
                        // 254: keep attachments on a body's gun in sync across the loaded area
                        // 252: keep the DEV profiler in sync after a reload
                        // 251: exact MP flashlight charge after inserting a battery
                        // 250: keep the owner of updated bags on a body in MP
                        // 249: retain unchanged icons on idle grids
                        // 248: news road
                        // 247: camp tree animation (2026-12-30)
                        // 244: expose snapshots through ZombieBuddy's no-arg constructor (2026-12-30)
                        // 243: inventory snapshots, TV noise and resource lifetime (author, 2026-12-30)
                        // 242: subpixel Viewpoint titles with fading edges (author, 2026-12-30)
                        // 240: Preview clothing extras on the inventory avatar (author, 2026-12-29)
                        // 239: Wait for Viewpoint and B42 before showing the click hint
                        // 238: Crossfade the two live outfits
                        // 237: Try on clothing in the inventory avatar
                        // 236: Upgrade verified winter DLSS installations (author, 2026-12-26)
                        // 235: Retire winter DLSS without WGL/DX unregister
                        // 234: Keep broken icons sharp on rebind
                        // 232: Scale and fade equipped container sections (author, 2026-12-25)
                        // 231: Viewpoint panel scroll during action refresh
                        // 218: Bar lighting, wrist and Tab continuity (author, 2026-12-21)
                        // 216: Winter bar 06.8 and FG timing (author, 2026-12-21)
                        // 214: Triple exposure at full lift during plush inspection (author, 2026-12-19)
                        // 189: ModStorage: verified saves and preset folders (author, 2026-12-14)
                          // 188: DEV item defaults writer for B42.23 (author, 2026-12-14)
                        // 186: release closed inventory windows (audit, 2026-12-13)
                        // 185: turn down the oil lamp on foot (2026-12-13)
                        // 184: hold the walking camera during bar conversations (2026-12-13)
                        // 183: the winter bar on foot, lighting and collisions (2026-12-13)
                        // 182: interactive raccoon in the winter bar (2026-12-13)
                        // 181: DEV reload and profiler source metadata on B42.23 (2026-12-12)
                        // 180: center and shorten the inventory search caret (2026-12-12)
                        // 179: layered clothing meshes on the avatar (2026-12-11)
                        // 176: the equipment model fades behind the Transparency card (2026-12-11)
                        // 174: ZombieBuddy watermark opacity follows menu hover (2026-12-08)
                        // 173: smooth sampling of recorded menu previews (2026-12-07)
                        // 172: settings preview atlas playback (2026-12-07)
                        // 171: scaled Knox fonts follow the same UI fade as the window (2026-11-24)
                        // 170: knoxInspectSceneAlpha - the detached 3D inspect view follows the settings transition (2026-11-24)
                        // 169: KnoxFirstRun.knoxBrushPass - the first run's logo: its X painted in two brush strokes (the author 2026-11-17)
                        // 168: KnoxViewpoint.VpScreenCursor - after Knox's screen opened by Tab the cursor goes back to looking (Viewpoint 0.1.7 kept it out, the author 2026-11-16)
                        // 167: KnoxViewpoint.take - the window key on a thing without containers dropped (Viewpoint 0.1.7 turned its loot menu off on it, the author 2026-11-16)
                        // 166: KnoxViewpoint - the containers' titles from ContainerMarks (Viewpoint 0.1.7 release: Knox's crosshair panel was off, the author 2026-11-16)
                        // 165: knoxHatchStripes - stripes of a given period and width (the free grid's zone, the author 2026-11-15)
                        // 164: KnoxUiBetween (161-163) taken out - the author 2026-11-15: the game ran slower with it; its code kept in .claude/perf/uiframes
                        // 163: KnoxUiBetween - one UI frame for each frame shown, made as soon as a frame goes to the screen (not on a clock of its own), kept until the step's own frame is on the screen, with the idle state's index (the author 2026-11-14: fresh in every frame, "no 'almost'")
                        // 162: KnoxUiBetween's counters (console.txt every 5 s on the author's computer, knoxUiBetweenState)
                        // 161: KnoxUiBetween - the UI every frame under Viewpoint's fixed tick (0.1.7-rc3+: the UI was drawn 30 a second at 120 FPS; the author 2026-11-14)
                        // 160: KnoxIconFx - a broken thing's grey picture: no dark edge, no stray dashes on its rim (the author 2026-11-14)
                        // 158: KnoxTiles - the category's glow (knoxTileFill, a part of a texture in the ready lists), a stack's picture up over its count's plate (the author 2026-11-13)
                        // 157: KnoxCarKey - a key works from any bag on the character and goes back there out of the ignition (the author 2026-11-13, bench ign_bag)
                        // 156: the undo games (stitches out, a splint off) and the pictures' plain RGBA texture; 155: knoxWoundDebug - where the health tab's pictures stop (the author's game 2026-11-11: words came, pictures did not)
                        // 154: the health tab as its mockup health_v3 (the author 2026-11-10): the wound pictures and mini-games drawn in Java (KnoxWoundArt, KnoxWoundGame, KnoxWoundCanvas), the body's light styles (KnoxHealthPaint: a bleeding's beat, an infection's noise, a fracture's scan, glass glints, healing breathing, blood running down, the rest dimmed), fonts past 44 px (KnoxFonts, scaled), knoxActionMaxTime
                        // 153: knoxBarCannot - no winter bar and no menu swipe on a Mac (the game's OpenGL 2.1 there) or without OpenGL 3.3: a Mac player's crashes (the author 2026-11-10)
                        // 152: the DEV reloader - knoxHot* (KnoxHot, KnoxHotEngine, KnoxHotJava): Lua files run again, the texts read again, classes swapped in a game that is going; only where knox_dev.txt is (the author 2026-11-10)
                        // 151: knoxUiPartAlpha - one window's own alpha (the hotbar's transparency); knoxContextDoneAt - the interact key did something (the hidden hotbar, the author 2026-11-10)
                        // 150: the game mode asked by name - 42.22 made getGameMode() return a GameMode, and the menu snapshot stopped being written (NoSuchMethodError); knoxGameMode for Lua's tutorial check (the author's console 2026-11-09)
                        // 149: knoxKeyName - key hints always in Latin letters, whatever layout the game started with (the author 2026-11-08)
                        // 148: Viewpoint 0.1.7-rc3's use key (G) goes through Knox's crosshair panel; OldPoint's rotation key asked in CameraController now (the author 2026-11-08)
                        // 147: a new jar hash on purpose. A Discord player had a stored ZombieBuddy denial of the v146 jar: its window never came back, and reinstalling the game or the mods does not clear it (the author 2026-11-06)
                        // 146: knoxOpenUrl also opens Knox's Discord invite (the news plate's second button, the author 2026-11-05)
                        // 145: a new jar hash on purpose. Update 13's signed jar was force-denied by ZombieBuddy; whoever had "Save decisions to disk" on keeps a stored denial of that hash, silently, with no row in its window (linlin, 2026-11-05)
                        // 144: the bar's frame no longer prints its build times (the author's decision before a release, 2026-11-04)
    }
}
