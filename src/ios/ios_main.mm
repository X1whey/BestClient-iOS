#include "ios_main.h"

#include <base/dbg.h>
#include <base/fs.h>
#include <base/log.h>

// Keep our own main, SDL_main.h would rename it to SDL_main otherwise.
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <SDL_syswm.h>

#include <cmath>

#import <AVFoundation/AVFoundation.h>

extern "C" int SDL_UIKitRunApp(int argc, char **argv, int (*mainFunction)(int, char **));
extern "C" int SDL_main(int argc, char **argv);

int main(int argc, char **argv)
{
	return SDL_UIKitRunApp(argc, argv, SDL_main);
}

void IosDisplayCutoutInsets(SDL_Window *pWindow, int *pLeft, int *pRight)
{
	*pLeft = 0;
	*pRight = 0;

	SDL_SysWMinfo Info;
	SDL_VERSION(&Info.version);
	dbg_assert(SDL_GetWindowWMInfo(pWindow, &Info) == SDL_TRUE, "Failed to determine window information: %s", SDL_GetError());

	// SDL uses the root view controller's view to render to, so its scale factor
	// converts the insets from points to the pixels of the drawable area.
	UIWindow *pUiWindow = Info.info.uikit.window;
	UIView *pView = pUiWindow != nil ? pUiWindow.rootViewController.view : nil;
	if(pView == nil)
	{
		*pLeft = 0;
		*pRight = 0;
		return;
	}
	const UIEdgeInsets Insets = pView.safeAreaInsets;
	const CGFloat Scale = pView.contentScaleFactor;

	UIInterfaceOrientation Orientation = UIInterfaceOrientationUnknown;
	if(pUiWindow.windowScene != nil)
		Orientation = pUiWindow.windowScene.interfaceOrientation;
	else if([UIApplication sharedApplication].windows.count > 0)
	{
		UIWindow *pCandidate = [UIApplication sharedApplication].windows.firstObject;
		if(pCandidate.windowScene != nil)
			Orientation = pCandidate.windowScene.interfaceOrientation;
	}

	// BestClient intentionally keeps the safe area on the cutout side only.
	// UIKit reports matching insets on both sides in landscape; only the side
	// that actually contains the cutout needs to hide content.
	if(Orientation == UIInterfaceOrientationLandscapeRight)
	{
		*pLeft = std::ceil(Insets.left * Scale);
	}
	else
	{
		*pRight = std::ceil(Insets.right * Scale);
	}
}

int IosKeyboardViewOffset(SDL_Window *pWindow)
{
	SDL_SysWMinfo Info;
	SDL_VERSION(&Info.version);
	if(SDL_GetWindowWMInfo(pWindow, &Info) != SDL_TRUE)
	{
		return 0;
	}

	UIView *pView = Info.info.uikit.window.rootViewController.view;
	const CGFloat Offset = -pView.frame.origin.y;
	return Offset > 0 ? std::ceil(Offset * pView.contentScaleFactor) : 0;
}

static UIWindow *gs_pIosKeyboardWindow = nil;
static volatile bool gs_IosAppBecameActive = false;
static volatile bool gs_IosInitialActiveHandled = false;
static id gs_pIosKeyboardObserver = nil;
static CGFloat gs_IosKeyboardHeightPoints = 0.0;

@interface CBcIosKeyboardObserver : NSObject
- (void)keyboardFrameChanged:(NSNotification *)pNotification;
@end

@implementation CBcIosKeyboardObserver
- (void)keyboardFrameChanged:(NSNotification *)pNotification
{
	UIWindow *pWindow = gs_pIosKeyboardWindow;
	if(pWindow == nil)
	{
		for(UIWindow *pCandidate in [UIApplication sharedApplication].windows)
		{
			if(pCandidate.isKeyWindow)
			{
				pWindow = pCandidate;
				break;
			}
		}
	}
	UIView *pView = pWindow.rootViewController.view;
	NSValue *pValue = pNotification.userInfo[UIKeyboardFrameEndUserInfoKey];
	if(pView == nil || pValue == nil)
	{
		gs_IosKeyboardHeightPoints = 0.0;
		return;
	}

	const CGRect ViewRect = [pView convertRect:[pValue CGRectValue] fromView:nil];
	const CGRect Intersection = CGRectIntersection(ViewRect, pView.bounds);
	gs_IosKeyboardHeightPoints = CGRectIsNull(Intersection) ? 0.0 : Intersection.size.height;
}
@end

static void EnsureIosKeyboardObserver()
{
	if(gs_pIosKeyboardObserver != nil)
	{
		return;
	}
	gs_pIosKeyboardObserver = [[CBcIosKeyboardObserver alloc] init];
	NSNotificationCenter *pCenter = [NSNotificationCenter defaultCenter];
	[pCenter addObserver:gs_pIosKeyboardObserver selector:@selector(keyboardFrameChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
	[pCenter addObserver:gs_pIosKeyboardObserver selector:@selector(keyboardFrameChanged:) name:UIKeyboardWillHideNotification object:nil];
}

int IosKeyboardHeight(SDL_Window *pWindow)
{
	SDL_SysWMinfo Info;
	SDL_VERSION(&Info.version);
	if(SDL_GetWindowWMInfo(pWindow, &Info) != SDL_TRUE)
	{
		return 0;
	}

	EnsureIosKeyboardObserver();
	UIWindow *pUiWindow = Info.info.uikit.window;
	if(pUiWindow == nil)
	{
		for(UIScene *pScene in [UIApplication sharedApplication].connectedScenes)
		{
			if([pScene isKindOfClass:[UIWindowScene class]])
			{
				UIWindowScene *pWindowScene = (UIWindowScene *)pScene;
				if(pWindowScene.windows.count > 0)
				{
					pUiWindow = pWindowScene.windows.firstObject;
					break;
				}
			}
		}
	}
	if(pUiWindow == nil)
	{
		for(UIWindow *pCandidate in [UIApplication sharedApplication].windows)
		{
			if(pCandidate.isKeyWindow)
			{
				pUiWindow = pCandidate;
				break;
			}
		}
	}
	gs_pIosKeyboardWindow = pUiWindow;
	UIView *pView = gs_pIosKeyboardWindow != nil ? gs_pIosKeyboardWindow.rootViewController.view : nil;
	if(pView == nil || gs_IosKeyboardHeightPoints <= 0.0)
	{
		return 0;
	}

	return (int)std::ceil(gs_IosKeyboardHeightPoints * pView.contentScaleFactor);
}

void IosHapticImpact()
{
	static UIImpactFeedbackGenerator *s_pGenerator = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
	[s_pGenerator impactOccurred];
}

void IosAudioSessionDeactivate()
{
	AVAudioSession *pSession = [AVAudioSession sharedInstance];
	NSError *pError = nil;
	[pSession setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:&pError];
	if(pError)
	{
		log_warn("ios", "Failed to deactivate audio session: %s", [[pError localizedDescription] UTF8String]);
	}
}

const char *InitIos()
{
	char *pBasePath = SDL_GetBasePath();
	if(!pBasePath)
	{
		return "Failed to determine the app base path.";
	}
	if(fs_chdir(pBasePath) != 0)
	{
		SDL_free(pBasePath);
		return "Failed to change current directory to the app bundle.";
	}
	log_info("ios", "Changed current directory to '%s'", pBasePath);
	SDL_free(pBasePath);

	if(!fs_is_dir("data"))
	{
		return "Missing data directory in app bundle. Ensure data is packaged into the app.";
	}

	EnsureIosKeyboardObserver();
	[[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *) {
		gs_IosAppBecameActive = true;
	}];
	return nullptr;
}

bool IosAppBecameActive()
{
	if(!gs_IosAppBecameActive)
		return false;
	gs_IosAppBecameActive = false;
	// The first "became active" notification fires during initial launch and
	// must not tear down freshly created sockets.
	if(!gs_IosInitialActiveHandled)
	{
		gs_IosInitialActiveHandled = true;
		return false;
	}
	return true;
}
