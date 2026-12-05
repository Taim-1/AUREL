#include <jni.h>
#include <algorithm>
#include <cmath>
#include <cstdint>

extern "C"
JNIEXPORT jfloatArray JNICALL
Java_com_aurel_aurel_nativeaudio_NativeAudioBridge_nativeAnalyzePcm16(
        JNIEnv* env, jclass, jshortArray input, jint requestedCount) {
    if (input == nullptr) return nullptr;

    const jsize arrayLength = env->GetArrayLength(input);
    const jsize count = std::max<jsize>(
            0, std::min<jsize>(arrayLength, static_cast<jsize>(requestedCount)));
    jfloat values[2] = {0.0F, 0.0F};

    if (count > 0) {
        jshort* samples = env->GetShortArrayElements(input, nullptr);
        if (samples == nullptr) return nullptr;

        long double sumSquares = 0.0L;
        std::int32_t peak = 0;
        for (jsize i = 0; i < count; ++i) {
            const std::int32_t sample = static_cast<std::int32_t>(samples[i]);
            peak = std::max(peak, std::abs(sample));
            const long double normalized =
                    static_cast<long double>(sample) / 32768.0L;
            sumSquares += normalized * normalized;
        }

        env->ReleaseShortArrayElements(input, samples, JNI_ABORT);
        values[0] = static_cast<jfloat>(
                std::sqrt(static_cast<double>(sumSquares / count)));
        values[1] = static_cast<jfloat>(peak / 32768.0);
    }

    jfloatArray output = env->NewFloatArray(2);
    if (output != nullptr) {
        env->SetFloatArrayRegion(output, 0, 2, values);
    }
    return output;
}
