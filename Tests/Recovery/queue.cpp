#include "bridge.h"
#include <cstring>
static int attempts;
API void *du_open(const char*,const char*,int cpu,char*) { return cpu ? nullptr : &attempts; }
API void du_close(void*) {}
API int du_embed(void*,int,const char*,float *row,char *err) {
 if(++attempts<=2) {strcpy_s(err,2048,"ZE_RESULT_ERROR_OUT_OF_HOST_MEMORY");return 0;}
 memset(row,0,768*sizeof(float)); row[0]=1;return 1;
}
API int du_images(void*,const char*,const char*,float*,char*) {return 0;}
API int du_pair(void*,const char*,const char*,float*,char*) {return 0;}
