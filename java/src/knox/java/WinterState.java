package knox.java;

import java.nio.ByteBuffer;
import org.lwjgl.BufferUtils;
import static org.lwjgl.opengl.GL33.*;

/**
 * The game owns the context on both sides of the bar (author, 16 Dec 2026).
 * Keep a copy across the character pass too. A clothes bake can bind its own
 * framebuffer and a failed scene must restore even the indexed UBO and samplers.
 * No GL calls in the world or the camp. Reuse all storage in the render loop.
 */
final class WinterState {
    private static final int[] ENABLES = {
        GL_BLEND, GL_DEPTH_TEST, GL_CULL_FACE, GL_SCISSOR_TEST, GL_STENCIL_TEST, GL_ALPHA_TEST,
        GL_MULTISAMPLE, GL_PROGRAM_POINT_SIZE, GL_FRAMEBUFFER_SRGB, GL_POLYGON_OFFSET_FILL,
        GL_SAMPLE_ALPHA_TO_COVERAGE, GL_DITHER
    };
    // Texture uploads during a live window resize must not inherit a row
    // stride, a crop or byte swapping from the last UI or portrait transfer.
    private static final int[] UNPACK = {
        GL_UNPACK_ROW_LENGTH, GL_UNPACK_SKIP_PIXELS, GL_UNPACK_SKIP_ROWS,
        GL_UNPACK_IMAGE_HEIGHT, GL_UNPACK_SKIP_IMAGES, GL_UNPACK_SWAP_BYTES
    };
    private final int[] unpackState = new int[UNPACK.length];
    private final boolean[] enabled = new boolean[ENABLES.length];
    final int[] viewport = new int[4];
    private final int[] scissor = new int[4];
    private final float[] range = new float[2], clear = new float[4];
    private final ByteBuffer mask = BufferUtils.createByteBuffer(4);
    private final int[] texture = new int[17 * 6];
    private int program, vao, vbo, indices, renderbuffer, uniform, clock, active, read, depthFunc, src, dst,
        srcA, dstA, eq, eqA, cull, front, pack, unpack, pixelIn, pixelOut, units;
    private long offset, length;
    private boolean depth, saved;
    private double clearDepth;
    int target;

    void push(int count) {
        target = glGetInteger(GL_DRAW_FRAMEBUFFER_BINDING);
        read = glGetInteger(GL_READ_FRAMEBUFFER_BINDING);
        glGetIntegerv(GL_VIEWPORT, viewport);
        glGetIntegerv(GL_SCISSOR_BOX, scissor);
        for (int i = 0; i < ENABLES.length; i++) enabled[i] = glIsEnabled(ENABLES[i]);
        depth = glGetBoolean(GL_DEPTH_WRITEMASK);
        depthFunc = glGetInteger(GL_DEPTH_FUNC);
        glGetFloatv(GL_DEPTH_RANGE, range);
        glGetFloatv(GL_COLOR_CLEAR_VALUE, clear);
        clearDepth = glGetDouble(GL_DEPTH_CLEAR_VALUE);
        glGetBooleanv(GL_COLOR_WRITEMASK, mask);
        src = glGetInteger(GL_BLEND_SRC_RGB);
        dst = glGetInteger(GL_BLEND_DST_RGB);
        srcA = glGetInteger(GL_BLEND_SRC_ALPHA);
        dstA = glGetInteger(GL_BLEND_DST_ALPHA);
        eq = glGetInteger(GL_BLEND_EQUATION_RGB);
        eqA = glGetInteger(GL_BLEND_EQUATION_ALPHA);
        cull = glGetInteger(GL_CULL_FACE_MODE);
        front = glGetInteger(GL_FRONT_FACE);
        pack = glGetInteger(GL_PACK_ALIGNMENT);
        unpack = glGetInteger(GL_UNPACK_ALIGNMENT);
        for (int i = 0; i < UNPACK.length; i++) unpackState[i] = glGetInteger(UNPACK[i]);
        pixelIn = glGetInteger(GL_PIXEL_UNPACK_BUFFER_BINDING);
        pixelOut = glGetInteger(GL_PIXEL_PACK_BUFFER_BINDING);
        program = glGetInteger(GL_CURRENT_PROGRAM);
        vao = glGetInteger(GL_VERTEX_ARRAY_BINDING);
        vbo = glGetInteger(GL_ARRAY_BUFFER_BINDING);
        // UI3DScene can leave an index stream on the compatibility VAO.
        // Binding that VAO alone does not undo a later mesh upload.
        indices = glGetInteger(GL_ELEMENT_ARRAY_BUFFER_BINDING);
        renderbuffer = glGetInteger(GL_RENDERBUFFER_BINDING);
        uniform = glGetInteger(GL_UNIFORM_BUFFER_BINDING);
        clock = glGetIntegeri(GL_UNIFORM_BUFFER_BINDING, 2);
        if (clock != 0) {
            offset = glGetInteger64i(GL_UNIFORM_BUFFER_START, 2);
            length = glGetInteger64i(GL_UNIFORM_BUFFER_SIZE, 2);
        }
        active = glGetInteger(GL_ACTIVE_TEXTURE);
        units = count;
        for (int i = 0, at = 0; i < units; i++) {
            glActiveTexture(GL_TEXTURE0 + i);
            texture[at++] = glGetInteger(GL_TEXTURE_BINDING_2D);
            texture[at++] = glGetInteger(GL_TEXTURE_BINDING_2D_MULTISAMPLE);
            texture[at++] = glGetInteger(GL_TEXTURE_BINDING_2D_ARRAY);
            texture[at++] = glGetInteger(GL_TEXTURE_BINDING_3D);
            texture[at++] = glGetInteger(GL_TEXTURE_BINDING_BUFFER);
            texture[at++] = glGetInteger(GL_SAMPLER_BINDING);
            if (texture[at-1] != 0) glBindSampler(i, 0);
        }
        glActiveTexture(GL_TEXTURE0);
        saved = true;
        for (int i = 0; i < UNPACK.length; i++) if (unpackState[i] != 0) glPixelStorei(UNPACK[i], 0);
        if (unpack != 4) glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
        if (pixelIn != 0) glBindBuffer(GL_PIXEL_UNPACK_BUFFER, 0);
        if (pixelOut != 0) glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
        glDisable(GL_FRAMEBUFFER_SRGB);
    }

    void pop() {
        if (!saved) return;
        saved = false;
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, target);
        glBindFramebuffer(GL_READ_FRAMEBUFFER, read);
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        glScissor(scissor[0], scissor[1], scissor[2], scissor[3]);
        for (int i = 0; i < ENABLES.length; i++) {
            if (enabled[i]) glEnable(ENABLES[i]);
            else glDisable(ENABLES[i]);
        }
        glDepthMask(depth);
        glDepthFunc(depthFunc);
        glDepthRange(range[0], range[1]);
        glClearColor(clear[0], clear[1], clear[2], clear[3]);
        glClearDepth(clearDepth);
        glColorMask(mask.get(0) != 0, mask.get(1) != 0, mask.get(2) != 0, mask.get(3) != 0);
        glBlendFuncSeparate(src, dst, srcA, dstA);
        glBlendEquationSeparate(eq, eqA);
        glCullFace(cull);
        glFrontFace(front);
        glPixelStorei(GL_PACK_ALIGNMENT, pack);
        glPixelStorei(GL_UNPACK_ALIGNMENT, unpack);
        for (int i = 0; i < UNPACK.length; i++) glPixelStorei(UNPACK[i], unpackState[i]);
        glBindBuffer(GL_PIXEL_UNPACK_BUFFER, pixelIn);
        glBindBuffer(GL_PIXEL_PACK_BUFFER, pixelOut);
        glUseProgram(program);
        glBindVertexArray(vao);
        glBindBuffer(GL_ARRAY_BUFFER, vbo);
        glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, indices);
        glBindRenderbuffer(GL_RENDERBUFFER, renderbuffer);
        if (clock != 0 && length > 0) glBindBufferRange(GL_UNIFORM_BUFFER, 2, clock, offset, length);
        else glBindBufferBase(GL_UNIFORM_BUFFER, 2, clock);
        glBindBuffer(GL_UNIFORM_BUFFER, uniform);
        for (int i = 0, at = 0; i < units; i++) {
            glActiveTexture(GL_TEXTURE0 + i);
            glBindTexture(GL_TEXTURE_2D, texture[at++]);
            glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, texture[at++]);
            glBindTexture(GL_TEXTURE_2D_ARRAY, texture[at++]);
            glBindTexture(GL_TEXTURE_3D, texture[at++]);
            glBindTexture(GL_TEXTURE_BUFFER, texture[at++]);
            glBindSampler(i, texture[at++]);
        }
        glActiveTexture(active);
        // The game's fixed-function texture cache may have observed a costume bake.
        zombie.core.textures.Texture.lastTextureID = -1;
    }
}
