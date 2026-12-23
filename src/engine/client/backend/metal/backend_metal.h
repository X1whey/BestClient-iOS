#ifndef ENGINE_CLIENT_BACKEND_METAL_BACKEND_METAL_H
#define ENGINE_CLIENT_BACKEND_METAL_BACKEND_METAL_H

#include <engine/client/backend/backend_base.h>

// Returns true if a Metal device can be created on this device.
bool MetalBackendAvailable();

// Returns the current drawable size in pixels for the SDL window.
void MetalBackendGetDrawableSize(SDL_Window *pWindow, int *pWidth, int *pHeight);

// Creates the native Metal command processor fragment.
CCommandProcessorFragment_GLBase *CreateMetalCommandProcessorFragment();

// Returns the last initialization error message of the Metal backend (may be empty).
const char *MetalBackendGetLastError();

// Shows an error message on screen when Metal failed to start.
void MetalBackendShowInitError(const char *pMessage);

#endif
