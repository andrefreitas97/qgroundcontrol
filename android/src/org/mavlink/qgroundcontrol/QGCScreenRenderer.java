package org.mavlink.qgroundcontrol;

import android.graphics.SurfaceTexture;
import android.opengl.EGL14;
import android.opengl.EGLConfig;
import android.opengl.EGLContext;
import android.opengl.EGLDisplay;
import android.opengl.EGLExt;
import android.opengl.EGLSurface;
import android.opengl.GLES11Ext;
import android.opengl.GLES20;
import android.util.Log;
import android.view.Surface;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.locks.LockSupport;

final class QGCScreenRenderer implements Runnable {
    private static final String TAG = "QGCScreenRenderer";
    private static final long FRAME_PERIOD_NS = 1000000000L / 15L;
    private static final float[] VERTICES = {
            -1f, -1f, 0f, 0f,
             1f, -1f, 1f, 0f,
            -1f,  1f, 0f, 1f,
             1f,  1f, 1f, 1f
    };
    private static final String VERTEX_SHADER =
            "attribute vec4 aPosition; attribute vec2 aTexCoord; uniform mat4 uTexMatrix; "
            + "varying vec2 vTexCoord; void main() { gl_Position = aPosition; "
            + "vTexCoord = (uTexMatrix * vec4(aTexCoord, 0.0, 1.0)).xy; }";
    private static final String FRAGMENT_SHADER =
            "#extension GL_OES_EGL_image_external : require\n"
            + "precision mediump float; varying vec2 vTexCoord; uniform samplerExternalOES uTexture; "
            + "void main() { gl_FragColor = texture2D(uTexture, vTexCoord); }";

    private final Surface encoderSurface;
    private final int width;
    private final int height;
    private final Runnable onFailure;
    private final CountDownLatch ready = new CountDownLatch(1);
    private final AtomicBoolean frameAvailable = new AtomicBoolean();
    private final float[] textureMatrix = new float[16];
    private final FloatBuffer vertices = ByteBuffer.allocateDirect(VERTICES.length * 4)
            .order(ByteOrder.nativeOrder()).asFloatBuffer();
    private volatile boolean active;
    private volatile Surface captureSurface;
    private Thread thread;
    private EGLDisplay eglDisplay = EGL14.EGL_NO_DISPLAY;
    private EGLContext eglContext = EGL14.EGL_NO_CONTEXT;
    private EGLSurface eglSurface = EGL14.EGL_NO_SURFACE;
    private SurfaceTexture texture;
    private int textureId;
    private int program;

    QGCScreenRenderer(Surface encoderSurface, int width, int height, Runnable onFailure) {
        this.encoderSurface = encoderSurface;
        this.width = width;
        this.height = height;
        this.onFailure = onFailure;
        vertices.put(VERTICES).position(0);
    }

    void start() throws InterruptedException {
        active = true;
        thread = new Thread(this, "QGCScreenRenderer");
        thread.start();
        if (!ready.await(5, TimeUnit.SECONDS) || captureSurface == null) {
            stop();
            throw new IllegalStateException("Screen renderer unavailable");
        }
    }

    Surface captureSurface() {
        return captureSurface;
    }

    void stop() {
        active = false;
        if (thread != null && thread != Thread.currentThread()) {
            thread.interrupt();
            try { thread.join(1500); } catch (InterruptedException error) {
                Thread.currentThread().interrupt();
            }
        }
        thread = null;
    }

    @Override
    public void run() {
        boolean initialized = false;
        try {
            initialize();
            initialized = true;
            ready.countDown();
            boolean hasFrame = false;
            long nextFrame = System.nanoTime();
            while (active) {
                if (frameAvailable.getAndSet(false)) {
                    texture.updateTexImage();
                    texture.getTransformMatrix(textureMatrix);
                    hasFrame = true;
                }
                if (hasFrame) render();
                nextFrame += FRAME_PERIOD_NS;
                long wait = nextFrame - System.nanoTime();
                if (wait > 0) LockSupport.parkNanos(wait);
                else nextFrame = System.nanoTime();
            }
        } catch (Throwable error) {
            if (active) {
                Log.e(TAG, "Screen rendering failed", error);
                if (initialized) onFailure.run();
            }
        } finally {
            ready.countDown();
            release();
        }
    }

    private void initialize() {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY);
        if (eglDisplay == EGL14.EGL_NO_DISPLAY || !EGL14.eglInitialize(eglDisplay, null, 0, null, 0))
            throw new IllegalStateException("EGL display unavailable");
        int[] attributes = {EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8,
                EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                0x3142, 1, EGL14.EGL_NONE};
        EGLConfig[] configs = new EGLConfig[1];
        int[] count = new int[1];
        if (!EGL14.eglChooseConfig(eglDisplay, attributes, 0, configs, 0, 1, count, 0)
                || count[0] == 0) throw new IllegalStateException("EGL config unavailable");
        eglContext = EGL14.eglCreateContext(eglDisplay, configs[0], EGL14.EGL_NO_CONTEXT,
                new int[]{EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE}, 0);
        if (eglContext == EGL14.EGL_NO_CONTEXT)
            throw new IllegalStateException("EGL context unavailable");
        eglSurface = EGL14.eglCreateWindowSurface(eglDisplay, configs[0], encoderSurface,
                new int[]{EGL14.EGL_NONE}, 0);
        if (eglSurface == EGL14.EGL_NO_SURFACE
                || !EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext))
            throw new IllegalStateException("EGL encoder surface unavailable");

        int[] textures = new int[1];
        GLES20.glGenTextures(1, textures, 0);
        textureId = textures[0];
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
                GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
                GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
                GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,
                GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE);
        texture = new SurfaceTexture(textureId);
        texture.setDefaultBufferSize(width, height);
        texture.setOnFrameAvailableListener(value -> frameAvailable.set(true));
        captureSurface = new Surface(texture);

        int vertex = compileShader(GLES20.GL_VERTEX_SHADER, VERTEX_SHADER);
        int fragment = compileShader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT_SHADER);
        program = GLES20.glCreateProgram();
        GLES20.glAttachShader(program, vertex);
        GLES20.glAttachShader(program, fragment);
        GLES20.glLinkProgram(program);
        GLES20.glDeleteShader(vertex);
        GLES20.glDeleteShader(fragment);
        int[] linked = new int[1];
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linked, 0);
        if (linked[0] == 0) throw new IllegalStateException("Screen shader unavailable");
    }

    private static int compileShader(int type, String source) {
        int shader = GLES20.glCreateShader(type);
        GLES20.glShaderSource(shader, source);
        GLES20.glCompileShader(shader);
        int[] compiled = new int[1];
        GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, compiled, 0);
        if (compiled[0] == 0) throw new IllegalStateException("Screen shader unavailable");
        return shader;
    }

    private void render() {
        GLES20.glViewport(0, 0, width, height);
        GLES20.glUseProgram(program);
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0);
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId);
        GLES20.glUniform1i(GLES20.glGetUniformLocation(program, "uTexture"), 0);
        GLES20.glUniformMatrix4fv(GLES20.glGetUniformLocation(program, "uTexMatrix"),
                1, false, textureMatrix, 0);
        int position = GLES20.glGetAttribLocation(program, "aPosition");
        int texCoord = GLES20.glGetAttribLocation(program, "aTexCoord");
        vertices.position(0);
        GLES20.glEnableVertexAttribArray(position);
        GLES20.glVertexAttribPointer(position, 2, GLES20.GL_FLOAT, false, 16, vertices);
        vertices.position(2);
        GLES20.glEnableVertexAttribArray(texCoord);
        GLES20.glVertexAttribPointer(texCoord, 2, GLES20.GL_FLOAT, false, 16, vertices);
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4);
        GLES20.glDisableVertexAttribArray(position);
        GLES20.glDisableVertexAttribArray(texCoord);
        EGLExt.eglPresentationTimeANDROID(eglDisplay, eglSurface, System.nanoTime());
        if (!EGL14.eglSwapBuffers(eglDisplay, eglSurface))
            throw new IllegalStateException("Screen frame swap failed");
    }

    private void release() {
        if (captureSurface != null) { captureSurface.release(); captureSurface = null; }
        if (texture != null) { texture.release(); texture = null; }
        if (program != 0) { GLES20.glDeleteProgram(program); program = 0; }
        if (textureId != 0) {
            GLES20.glDeleteTextures(1, new int[]{textureId}, 0);
            textureId = 0;
        }
        if (eglDisplay != EGL14.EGL_NO_DISPLAY) {
            EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE,
                    EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT);
            if (eglSurface != EGL14.EGL_NO_SURFACE)
                EGL14.eglDestroySurface(eglDisplay, eglSurface);
            if (eglContext != EGL14.EGL_NO_CONTEXT)
                EGL14.eglDestroyContext(eglDisplay, eglContext);
            EGL14.eglTerminate(eglDisplay);
        }
    }
}
