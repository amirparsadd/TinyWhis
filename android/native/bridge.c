#include <jni.h>
#include <stddef.h>

extern int transcribe(const jshort *, size_t, int, jchar *, size_t);

JNIEXPORT jstring JNICALL
Java_app_tinywhis_Recorder_decode(JNIEnv *env, jclass type, jshortArray samples,
                                 jint length, jint language) {
    if (length < 0 || length > (*env)->GetArrayLength(env, samples)) return NULL;
    jshort *pcm = (*env)->GetShortArrayElements(env, samples, NULL);
    if (!pcm) return NULL;
    jchar result[8192];
    int n = transcribe(pcm, length, language, result, sizeof(result) / sizeof(jchar));
    (*env)->ReleaseShortArrayElements(env, samples, pcm, JNI_ABORT);
    return n < 0 ? NULL : (*env)->NewString(env, result, n);
}
