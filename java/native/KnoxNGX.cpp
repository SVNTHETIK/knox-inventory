// Knox bar. NGX D3D11 shares only four staging resources with the GL renderer.
// No hooks, swap chain, global GL state or window ownership.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <jni.h>
#include <string>
#include <new>
#include <nvsdk_ngx.h>
#include <nvsdk_ngx_helpers.h>

// 26 Dec 2026, author: driver crash in wglDXUnregisterObjectNV on bar exit.
// Export NT handles instead. GL owns its imported references, D3D owns these.
struct Session {
    ID3D11Device *gpu{};
    ID3D11DeviceContext *ctx{};
    ID3D11Texture2D *tex[4]{};
    NVSDK_NGX_Parameter *params{};
    NVSDK_NGX_Handle *feature{};
    bool initialized{};
    unsigned w,h;
    HANDLE handles[4]{};
    IDXGIKeyedMutex *mutex[4]{};
    ~Session(){
        if(ctx)ctx->ClearState();
        if(feature)NVSDK_NGX_D3D11_ReleaseFeature(feature);
        if(params)NVSDK_NGX_D3D11_DestroyParameters(params);
        if(initialized)NVSDK_NGX_D3D11_Shutdown1(gpu);
        for(auto h:handles)if(h)CloseHandle(h);
        for(auto m:mutex)if(m)m->Release();
        for(auto t:tex)if(t)t->Release();
        if(ctx){ctx->Flush();ctx->Release();}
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
            desc.MiscFlags=D3D11_RESOURCE_MISC_SHARED_NTHANDLE|D3D11_RESOURCE_MISC_SHARED_KEYEDMUTEX;
            hr=gpu->CreateTexture2D(&desc,nullptr,&tex[i]);
            if(FAILED(hr))return hr;
            hr=tex[i]->QueryInterface(IID_PPV_ARGS(&mutex[i]));
            if(FAILED(hr))return hr;
            IDXGIResource1 *resource=nullptr;
            hr=tex[i]->QueryInterface(IID_PPV_ARGS(&resource));
            if(FAILED(hr))return hr;
            hr=resource->CreateSharedHandle(nullptr,DXGI_SHARED_RESOURCE_READ|DXGI_SHARED_RESOURCE_WRITE,nullptr,&handles[i]);
            resource->Release();
            if(FAILED(hr))return hr;
        }
        return 0;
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
extern "C" JNIEXPORT jlong BRIDGE(imageHandle)(JNIEnv*,jclass,jlong ptr,jint i){
    if(!ptr || i<0 || i>=4)return 0;
    return reinterpret_cast<jlong>(reinterpret_cast<Session*>(ptr)->handles[i]);
}
extern "C" JNIEXPORT jint BRIDGE(run)(JNIEnv*,jclass,jlong ptr,jfloat dx,jfloat dy,jboolean reset){
    auto s=reinterpret_cast<Session*>(ptr);
    NVSDK_NGX_D3D11_DLSS_Eval_Params p{};
    p.Feature.pInColor=s->tex[0]; p.Feature.pInOutput=s->tex[3];
    p.pInDepth=s->tex[1];p.pInMotionVectors=s->tex[2];
    p.InJitterOffsetX=dx;p.InJitterOffsetY=dy;
    p.InMVScaleX=float(s->w);p.InMVScaleY=float(s->h);
    p.InRenderSubrectDimensions={s->w,s->h};p.InReset=reset;
    // Key 0 starts each frame. GL writes inputs first, D3D writes output
    // first. The reader must receive key 1 before touching each image.
    // WAIT_TIMEOUT and WAIT_ABANDONED are positive but grant no usable image.
    int held=0;
    jint result=0;
    for(;held<4;++held){
        HRESULT hr=s->mutex[held]->AcquireSync(held==3?0:1,1000);
        if(hr!=S_OK){result=hr;break;}
    }
    if(held==4){
        auto rc=NGX_D3D11_EVALUATE_DLSS_EXT(s->ctx,s->feature,s->params,&p);
        if(NVSDK_NGX_FAILED(rc))result=rc;
    }
    while(held){
        --held;
        HRESULT hr=s->mutex[held]->ReleaseSync(held==3?1:0);
        if(hr!=S_OK && !result)result=hr;
    }
    return result;
}
extern "C" JNIEXPORT void BRIDGE(destroy)(JNIEnv*,jclass,jlong ptr){delete reinterpret_cast<Session*>(ptr);}
