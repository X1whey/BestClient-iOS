#ifndef IOS_IOS_MAIN_H
#define IOS_IOS_MAIN_H

#include <base/detect.h>
#if !defined(CONF_PLATFORM_IOS)
#error "This header should only be included when compiling for iOS"
#endif

/**
 * @defgroup iOS iOS
 *
 * iOS-specific functions.
 */

struct SDL_Window;

/**
 * Determines the insets of the drawable area of a window which are covered by
 * the cutout of the display, in pixels.
 *
 * @ingroup iOS
 *
 * Only the cutout hides content. The home indicator is drawn on top of the
 * content instead, so the entire height of the display stays usable.
 *
 * @param pWindow The window to determine the insets of.
 * @param pLeft Pointer to variable that will receive the left inset.
 * @param pRight Pointer to variable that will receive the right inset.
 */
void IosDisplayCutoutInsets(SDL_Window *pWindow, int *pLeft, int *pRight);

/**
 * Determines how far the view of a window has been moved up so the text input
 * stays above the screen keyboard, in pixels.
 *
 * @ingroup iOS
 *
 * SDL moves the entire view, so everything at the top of it is off-screen then.
 *
 * @param pWindow The window to determine the offset of.
 *
 * @return Number of pixels of the drawable area above the top of the screen.
 */
int IosKeyboardViewOffset(SDL_Window *pWindow);

/**
 * Determines the height of the screen keyboard of a window, in pixels.
 *
 * @ingroup iOS
 *
 * @param pWindow The window to determine the keyboard height of.
 *
 * @return Number of pixels of the drawable area covered by the screen keyboard.
 */
int IosKeyboardHeight(SDL_Window *pWindow);

/**
 * Plays a short haptic impact, if the device supports it.
 *
 * @ingroup iOS
 */
void IosHapticImpact();

/**
 * Initializes iOS specific runtime settings.
 *
 * @ingroup iOS
 *
 * This changes the current working directory to the app bundle so the data
 * files can be read directly from the packaged app.
 *
 * Failure must be handled by exiting the app.
 *
 * @return `nullptr` on success, error message on failure.
 */
const char *InitIos();

/**
 * Deactivates the iOS audio session when audio playback stops.
 *
 * @ingroup iOS
 */
void IosAudioSessionDeactivate();

/**
 * Returns true once after the app returned to the foreground.
 *
 * Used to trigger an immediate socket recreation instead of waiting for the
 * system to mark sockets as broken.
 */
bool IosAppBecameActive();

#endif // IOS_IOS_MAIN_H
