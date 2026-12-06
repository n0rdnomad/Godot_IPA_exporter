// One-time runtime preparation only. Never compiled during IPA export.
#import <UIKit/UIKit.h>
void godot_apple_embedded_plugins_initialize() {}
void godot_apple_embedded_plugins_deinitialize() {}
// Official 4.7.2 iOS archive references these SDL helpers but omits their definitions.
extern "C" bool SDL_IsIPad(void) {
    return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad;
}
extern "C" bool SDL_IsAppleTV(void) { return false; }
