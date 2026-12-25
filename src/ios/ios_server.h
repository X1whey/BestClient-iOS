#ifndef IOS_IOS_SERVER_H
#define IOS_IOS_SERVER_H

#include <base/detect.h>

#if !defined(CONF_PLATFORM_IOS)
#error "This header should only be included when compiling for iOS"
#endif

extern "C" int IosRunEmbeddedServer(int argc, const char **argv);
extern "C" void IosStopEmbeddedServer();

#endif
