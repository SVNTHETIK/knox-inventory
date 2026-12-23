package knox.java;

import static org.lwjgl.opengl.GL33.*;

import java.nio.FloatBuffer;
import org.joml.Matrix4f;
import org.lwjgl.BufferUtils;
import zombie.core.skinnedmodel.advancedanimation.AnimatedModel;
import zombie.core.skinnedmodel.model.Model;
import zombie.core.skinnedmodel.model.ModelInstance;
import zombie.core.skinnedmodel.model.VertexBufferObject;

/**
 * 16 Dec 2026. A second draw of the visible survivors' own meshes, with
 * this render's and the last render's palettes. The game's render data
 * belongs to a rotating queue. Do not retain it or look up the simulation's
 * next pose, and match by instance (not by draw order or clothing type).
 * Reuse the depth already tested for cutouts, sleeves and moving fingers.
 */
final class WinterMotion {
    private static final int PARTS = 192, FLOATS = 96 * 16;
    private static final class Slot {
        final Matrix4f last = new Matrix4f(), now = new Matrix4f();
        final FloatBuffer bones = BufferUtils.createFloatBuffer(FLOATS);
        ModelInstance instance;
        Model model;
        int seen, size, offset;
        boolean draw;
    }
    private final Slot[] cache = new Slot[PARTS];
    private final FloatBuffer packed = BufferUtils.createFloatBuffer(PARTS * 2 * FLOATS);
    private final FloatBuffer matrix = BufferUtils.createFloatBuffer(16);
    private int generation, n, texture, buffer, vao;
    private float oldX, oldY, dx, dy;
    private boolean capturing, disabled;
    int captured, rendered;

    void start(Neural pipe) {
        generation++;
        oldX = dx;
        oldY = dy;
        capturing = !disabled && pipe != null && pipe.enabled();
        if (capturing) {
            dx = pipe.offsetX;
            dy = pipe.offsetY;
        }
        packed.clear();
        captured = rendered = 0;
        for (int i = 0; i < n; i++) {
            Slot s = cache[i];
            s.draw = false;
            if (s.seen != generation - 1) {
                s.model = null;
                s.instance = null;
            }
        }
    }

    private Slot slot(ModelInstance instance) {
        Slot free = null;
        for (int i = 0; i < n; i++) {
            Slot s = cache[i];
            if (s.instance == instance) return s.seen == generation ? null : s;
            if (s.instance == null && free == null) free = s;
        }
        if (free != null || n == PARTS) return free;
        return cache[n++] = new Slot();
    }

    void pose(AnimatedModel.AnimatedModelInstanceRenderData data) {
        if (!capturing || data == null || data.modelInstance == null) return;
        try {
            Model model = data.modelInstance.model;
            if (model == null || model.mesh == null || !model.isReady()) return;
            FloatBuffer palette = data.matrixPalette;
            int size = model.isStatic ? 16 : palette == null ? 0 : palette.limit();
            if (size == 0 || size > FLOATS || (size & 15) != 0) return;
            Slot s = slot(data.modelInstance);
            if (s == null) return;
            s.draw = s.seen == generation-1 && s.model == model && s.size == size;
            s.last.set(s.now);
            VertexBufferObject.getModelViewProjection(s.now);
            s.offset = packed.position() / 4;
            if (s.draw) {
                packed.put(packed.position()+size, s.bones, 0, size);
            }
            if (model.isStatic) data.xfrm.get(0, s.bones);
            else s.bones.put(0, palette, 0, size);
            if (s.draw) {
                packed.put(packed.position(), s.bones, 0, size);
                packed.position(packed.position()+2*size);
            }
            s.seen = generation;
            s.instance = data.modelInstance;
            s.model = model;
            s.size = size;
            captured++;
        } catch (RuntimeException | LinkageError e) {
            fail(e);
        }
    }

    private void fail(Throwable e) {
        if (!disabled) System.out.println("[Knox] winter character motion unavailable: " + e);
        disabled = true;
        capturing = false;
    }

    void draw(int now, int last, int range, int shift) {
        if (!capturing || packed.position() == 0) return;
        capturing = false;
        int size = packed.position();
        packed.flip();
        glActiveTexture(GL_TEXTURE12);
        try {
            if (vao == 0) {
                vao = glGenVertexArrays();
                buffer = glGenBuffers();
                texture = glGenTextures();
            }
            glBindVertexArray(vao);
            glBindBuffer(GL_ARRAY_BUFFER, buffer);
            glBufferData(GL_ARRAY_BUFFER, packed, GL_STREAM_DRAW);
            glBindTexture(GL_TEXTURE_BUFFER, texture);
            glTexBuffer(GL_TEXTURE_BUFFER, GL_RGBA32F, buffer);
            glUniform2f(shift, oldX, oldY);
            for (int i = 0; i < n; i++) {
                Slot s = cache[i];
                if (!s.draw || s.model == null || s.offset * 4 + 2*s.size > size) continue;
                glUniformMatrix4fv(now, false, s.now.get(matrix));
                glUniformMatrix4fv(last, false, s.last.get(matrix));
                glUniform3i(range, s.offset, s.size / 4, s.model.isStatic ? 1 : 0);
                // Null avoids writing the game's MVP into the motion program.
                s.model.mesh.Draw(null);
                rendered++;
            }
        } catch (RuntimeException | LinkageError e) {
            fail(e);
        } finally {
            glActiveTexture(GL_TEXTURE12);
            glBindTexture(GL_TEXTURE_BUFFER, 0);
            glBindVertexArray(0);
        }
    }

    void close() {
        if (vao != 0) glDeleteVertexArrays(vao);
        if (texture != 0) glDeleteTextures(texture);
        if (buffer != 0) glDeleteBuffers(buffer);
        vao = texture = buffer = 0;
        for (int i = 0; i < n; i++) {
            cache[i].instance = null;
            cache[i].model = null;
        }
        capturing = false;
    }

    // Only the position stream and the skin weights are needed. The game's
    // palette and rigid attachment transforms are row-major.
    static final String VERTEX = """
        #version 330 core
        layout(location=0) in vec3 point;
        layout(location=2) in vec4 weights;
        layout(location=3) in vec4 joints;
        uniform mat4 uNow, uLast;
        uniform samplerBuffer uPose;
        uniform ivec3 uRange;
        out vec4 before;
        mat4 pose(int base, int bone) {
            int at=base+clamp(4*bone,0,uRange.y-4);
            return transpose(mat4(texelFetch(uPose,at),texelFetch(uPose,at+1),
                                  texelFetch(uPose,at+2),texelFetch(uPose,at+3)));
        }
        vec4 skin(int base) {
            vec4 source=vec4(point,1.);
            if (uRange.z!=0) return pose(base,0)*source;
            mat4 mixed=mat4(0.);
            for(int i=0;i<4;i++) if(weights[i]>0.) mixed+=pose(base,int(joints[i]))*weights[i];
            return mixed*source;
        }
        void main() {
            before=uLast*skin(uRange.x+uRange.y);
            gl_Position=uNow*skin(uRange.x);
        }
        """;
    static final String FRAGMENT = """
        #version 330 core
        layout(location=1) out vec2 velocity;
        in vec4 before;
        uniform sampler2D uSceneZ;
        uniform vec2 uTexel,uShift,uOldShift;
        void main() {
            float z=texelFetch(uSceneZ,ivec2(gl_FragCoord.xy),0).r;
            if (before.w<=.00001 || abs(gl_FragCoord.z-z)>0.00000036) discard;
            vec2 uv=(gl_FragCoord.xy-uShift+uOldShift)*uTexel;
            velocity=clamp(before.xy*(.5/before.w)+.5-uv,-1.,1.);
        }
        """;
}
