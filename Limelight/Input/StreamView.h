//
//  StreamView.h
//  Moonlight
//
//  Created by Cameron Gutman on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "ControllerSupport.h"
#import "OnScreenControls.h"
#import "StreamConfiguration.h"

@protocol UserInteractionDelegate <NSObject>

- (void) userInteractionBegan;
- (void) userInteractionEnded;

@end

#if TARGET_OS_TV
@interface StreamView : UIView <UITextFieldDelegate>
#else
@interface StreamView : UIView <UITextFieldDelegate, UIPointerInteractionDelegate>
#endif

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig;
- (void) showOnScreenControls;
// Opens or closes the keyboard, like the three-finger tap
- (void) toggleKeyboard;
// Hides Moonlight's own on-screen controls while something else provides them.
// Call again with YES to re-apply after the level may have changed.
- (void) setOnScreenControlsSuppressed:(BOOL)suppressed;
- (OnScreenControlsLevel) getCurrentOscState;
- (CGSize) getVideoAreaSize;

#if !TARGET_OS_TV
- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse;
// For a keyboard drawn by the app. A character is typed the way the system keyboard's are.
- (void) typeCharacter:(unichar)character shift:(BOOL)shift;
// A key going down or up, by Windows key code, sent as KeyboardSupport does
- (void) sendKeyCode:(short)keyCode down:(BOOL)down;
#endif

@end
