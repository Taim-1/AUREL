#include <jni.h>
#include <algorithm>
#include <cmath>
extern "C" JNIEXPORT jfloatArray JNICALL
Java_com_aurel_aurel_nativeaudio_NativeAudioBridge_analyzePcm16(JNIEnv* env,jclass,jshortArray input){
 if(input==nullptr)return nullptr;const jsize n=env->GetArrayLength(input);jfloat values[2]={0.0f,0.0f};
 if(n>0){jshort* data=env->GetShortArrayElements(input,nullptr);if(data==nullptr)return nullptr;
  double sum=0.0;float peak=0.0f;for(jsize i=0;i<n;++i){float v=static_cast<float>(data[i])/32768.0f;
   peak=std::max(peak,std::fabs(v));sum+=static_cast<double>(v)*v;}
  env->ReleaseShortArrayElements(input,data,JNI_ABORT);values[0]=static_cast<float>(std::sqrt(sum/n));values[1]=peak;}
 jfloatArray out=env->NewFloatArray(2);if(out!=nullptr)env->SetFloatArrayRegion(out,0,2,values);return out;
}