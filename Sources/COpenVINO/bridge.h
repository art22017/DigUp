#pragma once
#ifdef __cplusplus
#define API extern "C" __declspec(dllexport)
#else
#define API __declspec(dllimport)
#endif
API void *du_open(const char *folder, const char *cache, int mode, char *error);
API void du_close(void *ctx);
API int du_embed(void *ctx, int kind, const char *input, float *output, char *error);
API int du_images(void *ctx, const char *first, const char *second, float *output, char *error);
API int du_pair(void *ctx, const char *first, const char *second, float *output, char *error);
