// Knox bar. NGX D3D11 shares only four staging resources with the GL renderer.
// No hooks, swap chain, global GL state or window ownership.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <gl/GL.h>
#include <jni.h>
#include <string>
#include <new>
#include <nvsdk_ngx.h>
#include <nvsdk_ngx_helpers.h>

using Open = HANDLE(WINAPI*)(void*);
using Close = BOOL(WINAPI*)(HANDLE);
using Register = HANDLE(WINAPI*)(HANDLE,void*,GLuint,GLenum,GLenum);
using Unregister = BOOL(WINAPI*)(HANDLE,HANDLE);
using Access = BOOL(WINAPI*)(HANDLE,GLint,HANDLE*);
struct Session {
    ID3D11Device *gpu{};
    ID3D11DeviceContext *ctx{};
    ID3D11Texture2D *tex[4]{};
    NVSDK_NGX_Parameter *params{};
    NVSDK_NGX_Handle *feature{};
    bool initialized{},locked{};
    unsigned w,h;
    HANDLE interop{},objects[4]{};
    Close close{};
    Unregister remove{};
    Access lock{},unlock{};
    ~Session(){
        if(interop){
            if(locked)unlock(interop,4,objects);
            for(auto o:objects)if(o)remove(interop,o);
            close(interop);
        }
        if(feature)NVSDK_NGX_D3D11_ReleaseFeature(feature);
        if(params)NVSDK_NGX_D3D11_DestroyParameters(params);
        if(initialized)NVSDK_NGX_D3D11_Shutdown1(gpu);
        for(auto t:tex)if(t)t->Release();
        if(ctx)ctx->Release();
        if(gpu)gpu->Release();
    }
    unsigned init(const wchar_t* path,const wchar_t* data,unsigned ow,unsigned oh,int scale){
        HRESULT hr=D3D11CreateDevice(nullptr,D3D_DRIVER_TYPE_HARDWARE,nullptr,0,nullptr,0,
                                    D3D11_SDK_VERSION,&gpu,nullptr,&ctx);
        if(FAILED(hr))return hr;
        NVSDK_NGX_FeatureCommonInfo info{};
        info.PathListInfo={&path,1};
        auto rc=NVSDK_NGX_D3D11_Init_with_ProjectID("afbd8c53-fcc2-4e31-b809-84dcc7114561",
            NVSDK_NGX_ENGINE_TYPE_CUSTOM,"1.0",data,gpu,&info);
        if(NVSDK_NGX_FAILED(rc))return rc;
        initialized=true;
        rc=NVSDK_NGX_D3D11_GetCapabilityParameters(&params);
        if(NVSDK_NGX_FAILED(rc))return rc;
        int available=0;
        params->Get(NVSDK_NGX_Parameter_SuperSampling_Available,&available);
        if(!available)return 2;
        NVSDK_NGX_DLSS_Create_Params p{};
        p.Feature.InWidth=w; p.Feature.InHeight=h;
        p.Feature.InTargetWidth=ow; p.Feature.InTargetHeight=oh;
        p.Feature.InPerfQualityValue=scale==100?NVSDK_NGX_PerfQuality_Value_DLAA:
            scale==67?NVSDK_NGX_PerfQuality_Value_MaxQuality:scale==58?NVSDK_NGX_PerfQuality_Value_Balanced:
            scale==50?NVSDK_NGX_PerfQuality_Value_MaxPerf:NVSDK_NGX_PerfQuality_Value_UltraPerformance;
        p.InFeatureCreateFlags=NVSDK_NGX_DLSS_Feature_Flags_MVLowRes;
        rc=NGX_D3D11_CREATE_DLSS_EXT(ctx,&feature,params,&p);
        if(NVSDK_NGX_FAILED(rc))return rc;
        for(int i=0;i<4;i++){
            D3D11_TEXTURE2D_DESC desc{};
            desc.Width=i==3?ow:w;desc.Height=i==3?oh:h;
            desc.ArraySize=desc.MipLevels=desc.SampleDesc.Count=1;
            desc.Format=i==1?DXGI_FORMAT_R32_FLOAT:i==2?DXGI_FORMAT_R16G16_FLOAT:DXGI_FORMAT_R16G16B16A16_FLOAT;
            desc.BindFlags=D3D11_BIND_SHADER_RESOURCE|D3D11_BIND_RENDER_TARGET|D3D11_BIND_UNORDERED_ACCESS;
            hr=gpu->CreateTexture2D(&desc,nullptr,&tex[i]);
            if(FAILED(hr))return hr;
        }
        return 0;
    }
    bool attach(jint *ids){
        auto open=(Open)wglGetProcAddress("wglDXOpenDeviceNV");
        auto reg=(Register)wglGetProcAddress("wglDXRegisterObjectNV");
        close=(Close)wglGetProcAddress("wglDXCloseDeviceNV");
        remove=(Unregister)wglGetProcAddress("wglDXUnregisterObjectNV");
        lock=(Access)wglGetProcAddress("wglDXLockObjectsNV");
        unlock=(Access)wglGetProcAddress("wglDXUnlockObjectsNV");
        if(!open||!reg||!close||!remove||!lock||!unlock)return false;
        interop=open(gpu);
        if(!interop)return false;
        for(int i=0;i<4;i++){
            objects[i]=reg(interop,tex[i],ids[i],GL_TEXTURE_2D,1); // WGL_ACCESS_READ_WRITE_NV
            if(!objects[i])return false;
        }
        return true;
    }
};
static std::wstring chars(JNIEnv* env,jstring s){
    auto p=env->GetStringChars(s,nullptr);
    if(!p)return {};
    std::wstring val((const wchar_t*)p,env->GetStringLength(s));
    env->ReleaseStringChars(s,p);return val;
}
#define BRIDGE(name) JNICALL Java_knox_java_KnoxNGX_##name
extern "C" JNIEXPORT jlong BRIDGE(create)(JNIEnv* env,jclass,jstring path,jstring cache,jint w,jint h,jint ow,jint oh,jint scale){
    auto s=new(std::nothrow) Session{};
    if(!s)return 0;
    s->w=w;s->h=h;
    unsigned code=s->init(chars(env,path).c_str(),chars(env,cache).c_str(),ow,oh,scale);
    if(code){delete s;return -static_cast<jlong>(code);}
    return reinterpret_cast<jlong>(s);
}
extern "C" JNIEXPORT jboolean BRIDGE(attach)(JNIEnv* env,jclass,jlong ptr,jintArray ids){
    jint names[4];env->GetIntArrayRegion(ids,0,4,names);
    return reinterpret_cast<Session*>(ptr)->attach(names);
}
extern "C" JNIEXPORT jboolean BRIDGE(access)(JNIEnv*,jclass,jlong ptr,jboolean acquire){
    auto s=reinterpret_cast<Session*>(ptr);
    if(s->locked==bool(acquire))return false;
    if(!(acquire?s->lock:s->unlock)(s->interop,4,s->objects))return false;
    s->locked=acquire;return true;
}
extern "C" JNIEXPORT jint BRIDGE(run)(JNIEnv*,jclass,jlong ptr,jfloat dx,jfloat dy,jboolean reset){
    auto s=reinterpret_cast<Session*>(ptr);
    NVSDK_NGX_D3D11_DLSS_Eval_Params p{};
    p.Feature.pInColor=s->tex[0]; p.Feature.pInOutput=s->tex[3];
    p.pInDepth=s->tex[1];p.pInMotionVectors=s->tex[2];
    p.InJitterOffsetX=dx;p.InJitterOffsetY=dy;
    p.InMVScaleX=float(s->w);p.InMVScaleY=float(s->h);
    p.InRenderSubrectDimensions={s->w,s->h};p.InReset=reset;
    auto rc=NGX_D3D11_EVALUATE_DLSS_EXT(s->ctx,s->feature,s->params,&p);
    return NVSDK_NGX_FAILED(rc)?rc:0;
}
extern "C" JNIEXPORT void BRIDGE(destroy)(JNIEnv*,jclass,jlong ptr){delete reinterpret_cast<Session*>(ptr);}
