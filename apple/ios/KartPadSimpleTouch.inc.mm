// Simple touch controls for iPhone and iPad (HOME › Settings › Controls › Touch layout; the default).
// They follow what the player is doing, as the phone controller page does (web/phone/index.html):
// A and B in the menus, with a stick that presses the D-pad; in a race the stick (or tilt), Drift,
// Item, Trick and B, with A only for the countdown and after a fall while Auto-accelerate holds it
// the rest of the race (the game thread adds it: KartPadMobileReadClassicInputForPlayer). With
// Auto-accelerate off, or while KartPad can't read the race, A sits beside Drift all race. The stick
// shows only while it's held, wherever the thumb lands. Pause, Tilt (in a race) and, when the race
// can't be read, a Race/Menus switch sit top left; ••• (HOME) stays top right. Full is SunPad's
// GameCube layout. The race view is local player 1's, from the game's memory
// (kartpad/network/phone_race.h). Input goes to SunPad's mixer as touch, like SunPad's own
// controls; one layout is live at a time.
// Included by KartPadRuntimeOverlayHost.mm, after the race-view and auto-accelerate state.

#include "KartPadStyle.h"

#include <cstring>

using kartpad::phone_pad::RaceView;

static NSString *const kKartPadTouchLayoutKey = @"KartPadTouchLayout";  // "simple" (default) or "full"
static NSString *const kKartPadTouchLeftyKey = @"KartPadTouchLefty";
static BOOL KartPadSimpleTouchEnabled() {
  return ![[NSUserDefaults.standardUserDefaults stringForKey:kKartPadTouchLayoutKey] isEqualToString:@"full"];
}
static BOOL KartPadTouchLefty() { return [NSUserDefaults.standardUserDefaults boolForKey:kKartPadTouchLeftyKey]; }

// Item held this long keeps the item held behind the kart after the thumb lifts (unless it flicks
// on the way off). A held this long, with Touch auto-accelerate on, where A shows all race, keeps
// accelerating. Item stays pressed at least kKPTItemMin, for the game to see a quick flick, and its
// aim a moment after it's let go.
static const NSTimeInterval kKPTItemHold = 0.35, kKPTALock = 1.0, kKPTItemMin = 0.08, kKPTAimAfter = 0.15;

// A KartPad button face (KartPadStyle.h's KPButtonFace) in any corner radius, for round keys.
static void KPTFace(CGContextRef c, CGRect r, CGFloat radius, BOOL accent, BOOL highlight, BOOL pressed, CGFloat ledge) {
  CGRect body = CGRectMake(r.origin.x, r.origin.y, r.size.width, r.size.height - ledge);
  radius = std::min(radius, std::min(body.size.width, body.size.height) / 2);
  KPFill(c, CGRectOffset(body, 0, ledge), accent ? KPP->accentLedge : highlight ? KPP->accentStroke : KPP->ledge, radius);
  if (pressed) body = CGRectOffset(body, 0, ledge - 1);
  unsigned top = accent ? KPP->accentTop : highlight ? KPP->selectedTop : KPP->buttonTop;
  unsigned bottom = accent ? KPP->accentBottom : highlight ? KPP->selectedBottom : KPP->buttonBottom;
  if (pressed) std::swap(top, bottom);
  KPGradientFill(c, body, radius, top, bottom);
  KPStroke(c, body, accent || highlight ? KPP->accentStroke : KPP->buttonStroke, highlight ? 2.5 : 1.25, radius);
  if (pressed) return;
  const CGRect gloss = CGRectInset(body, 3.5, 3.5);
  const CGFloat round = std::max(CGFloat(0), radius - 3.5);
  CGPathRef path = CGPathCreateWithRoundedRect(gloss, round, round, nullptr);
  CGContextSaveGState(c);
  CGContextAddPath(c, path);
  CGContextSetLineWidth(c, 1);
  CGContextReplacePathWithStrokedPath(c);
  CGContextClip(c);
  CGPathRelease(path);
  const CGFloat alpha = KPP->gloss * (accent ? .45 : 1), colors[] = {1, 1, 1, alpha, 1, 1, 1, alpha, 1, 1, 1, 0};
  const CGFloat stops[] = {0, .45, .9};
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGGradientRef gradient = CGGradientCreateWithColorComponents(space, colors, stops, 3);
  CGContextDrawLinearGradient(c, gradient, CGPointMake(0, gloss.origin.y), CGPointMake(0, CGRectGetMaxY(gloss)), 0);
  CGGradientRelease(gradient);
  CGColorSpaceRelease(space);
  CGContextRestoreGState(c);
}
static void KPTTriangle(CGContextRef c, CGPoint center, CGFloat size, int direction, unsigned ink) {
  // direction: 0 up, 1 down, 2 left, 3 right.
  static const CGFloat dx[] = {0, 0, -1, 1}, dy[] = {-1, 1, 0, 0};
  const CGFloat ax = dx[direction], ay = dy[direction], h = size * .5;
  KPSetInk(c, ink);
  CGContextMoveToPoint(c, center.x + ax * h, center.y + ay * h);
  CGContextAddLineToPoint(c, center.x - ax * h + ay * h, center.y - ay * h + ax * h);
  CGContextAddLineToPoint(c, center.x - ax * h - ay * h, center.y - ay * h - ax * h);
  CGContextClosePath(c);
  CGContextFillPath(c);
}

typedef NS_ENUM(NSInteger, KPTKeyKind) { KPTKeyPlain, KPTKeyRound, KPTKeyItem, KPTKeyPause, KPTKeyPill, KPTKeyTilt, KPTKeySeam };

// A steering wheel, turned as the phone is (the Tilt button's icon).
@interface KartPadTouchWheel : UIView
@end
@implementation KartPadTouchWheel
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.contentMode = UIViewContentModeRedraw;
  }
  return self;
}
- (void)drawRect:(CGRect)rect {
  (void)rect;
  CGContextRef c = UIGraphicsGetCurrentContext();
  KPUsePalette(self);
  const CGFloat side = std::min(self.bounds.size.width, self.bounds.size.height), w = std::max<CGFloat>(1.8, side * .1);
  const CGPoint m = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
  const CGFloat r = side / 2 - w / 2;
  KPSetInk(c, KPP->icon);
  CGContextSetLineWidth(c, w);
  CGContextSetLineCap(c, kCGLineCapRound);
  CGContextStrokeEllipseInRect(c, CGRectMake(m.x - r, m.y - r, r * 2, r * 2));
  CGContextFillEllipseInRect(c, CGRectMake(m.x - r * .28, m.y - r * .28, r * .56, r * .56));
  KPLine(c, m.x - r, m.y, m.x + r, m.y);
  KPLine(c, m.x, m.y, m.x, m.y + r);
  // The top of the wheel, to see it turn.
  KPSetInk(c, KPP->accentBottom);
  CGContextSetLineWidth(c, w * 1.4);
  KPLine(c, m.x, m.y - r - w * .4, m.x, m.y - r + w * 1.6);
}
@end

// One button. Drawn on its own, so a press redraws only that button.
@interface KartPadTouchKey : UIView
@property(nonatomic) KPTKeyKind kind;
@property(nonatomic) uint16_t bits;  // SunPad buttons it presses
@property(nonatomic, copy) NSString *label;
@property(nonatomic) BOOL primary, pressed, lit;
@property(nonatomic) int aim;  // Item: 1 forward, -1 back
@property(nonatomic) CGFloat unit;
@property(nonatomic, strong) KartPadTouchWheel *wheel;  // Tilt only
@end

@implementation KartPadTouchKey
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.contentMode = UIViewContentModeRedraw;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
  }
  return self;
}
- (void)setPressed:(BOOL)pressed { if (_pressed != pressed) { _pressed = pressed; [self setNeedsDisplay]; [self setNeedsLayout]; } }
- (void)setLit:(BOOL)lit { if (_lit != lit) { _lit = lit; [self setNeedsDisplay]; } }
- (void)setAim:(int)aim { if (_aim != aim) { _aim = aim; [self setNeedsDisplay]; } }
- (void)setLabel:(NSString *)label {
  if ([_label isEqualToString:label]) return;
  _label = [label copy];
  self.accessibilityLabel = label;
  [self setNeedsDisplay];
}
- (CGFloat)ledge { return std::max<CGFloat>(2.5, self.unit * .9); }
- (void)layoutSubviews {
  [super layoutSubviews];
  if (!self.wheel) return;
  // The wheel sits at the pill's left end and drops with the face when pressed.
  const CGFloat ledge = self.ledge, h = self.bounds.size.height - ledge, side = h * .52;
  const CGAffineTransform turn = self.wheel.transform;
  self.wheel.transform = CGAffineTransformIdentity;
  self.wheel.frame = CGRectMake(h * .32, (h - side) / 2 + (self.pressed ? ledge - 1 : 0), side, side);
  self.wheel.transform = turn;
}
- (void)drawRect:(CGRect)rect {
  (void)rect;
  KPUsePalette(self);
  CGContextRef c = UIGraphicsGetCurrentContext();
  if (self.kind == KPTKeySeam) {
    // A dot between two buttons: a thumb here presses both.
    KPSetInk(c, KPP->buttonStroke);
    const CGFloat d = self.unit * 1.6;
    CGContextFillEllipseInRect(c, CGRectMake(CGRectGetMidX(self.bounds) - d / 2, CGRectGetMidY(self.bounds) - d / 2, d, d));
    return;
  }
  const CGRect r = self.bounds;
  const CGFloat u = self.unit, ledge = self.ledge;
  const BOOL round = self.kind == KPTKeyRound, pill = self.kind == KPTKeyPill || self.kind == KPTKeyPause ||
                                                     self.kind == KPTKeyTilt;
  const CGFloat radius = round || pill ? r.size.height : u * 3.4;
  KPTFace(c, r, radius, self.primary, self.lit && !self.primary, self.pressed, ledge);
  CGRect face = CGRectMake(0, self.pressed ? ledge - 1 : 0, r.size.width, r.size.height - ledge);
  const unsigned ink = self.primary ? 0xffffff : KPP->text;
  if (self.lit && self.primary) {
    // A held by its lock: AUTO under the letter, and a ring.
    KPStroke(c, CGRectInset(face, 2, 2), 0xffffff, 2, face.size.height / 2, .85);
    KPCentredLabel(c, self.label, CGRectOffset(face, 0, -face.size.height * .08), face.size.height * .36, ink,
                   UIFontWeightBold);
    KPCentredLabel(c, @"AUTO", CGRectMake(face.origin.x, CGRectGetMaxY(face) - face.size.height * .3, face.size.width,
                                          face.size.height * .14),
                   face.size.height * .11, ink, UIFontWeightHeavy);
    return;
  }
  switch (self.kind) {
  case KPTKeyItem: {
    // Two rules split it in three: the top throws forward, the bottom back.
    const CGFloat third = face.size.height * .32;
    if (self.aim != 0) {
      const CGRect band = self.aim > 0 ? CGRectMake(face.origin.x, face.origin.y, face.size.width, third)
                                       : CGRectMake(face.origin.x, CGRectGetMaxY(face) - third, face.size.width, third);
      KPFill(c, CGRectInset(band, 1.5, 1.5), KPP->accentTop, u * 2.6, .45);
    }
    KPSetInk(c, self.lit ? KPP->accentStroke : KPP->buttonStroke);
    CGContextSetLineWidth(c, 1);
    for (CGFloat y : {face.origin.y + third, CGRectGetMaxY(face) - third})
      KPLine(c, CGRectGetMidX(face) - face.size.width * .23, y, CGRectGetMidX(face) + face.size.width * .23, y);
    const CGFloat arrow = std::min(face.size.width * .3, third * .42);
    KPTTriangle(c, CGPointMake(CGRectGetMidX(face), face.origin.y + third / 2), arrow, 0,
                self.aim > 0 ? KPP->accentBottom : KPP->icon);
    KPTTriangle(c, CGPointMake(CGRectGetMidX(face), CGRectGetMaxY(face) - third / 2), arrow, 1,
                self.aim < 0 ? KPP->accentBottom : KPP->icon);
    KPCentredLabel(c, self.label, face, std::min(u * 4.4, face.size.width * .3), self.lit ? KPP->accentBottom : ink,
                   UIFontWeightBold);
    break;
  }
  case KPTKeyPause: {
    const CGFloat h = face.size.height * .36, w = std::max<CGFloat>(2.5, face.size.height * .09);
    for (CGFloat x : {CGRectGetMidX(face) - w * 1.6, CGRectGetMidX(face) + w * .6})
      KPFill(c, CGRectMake(x, CGRectGetMidY(face) - h / 2, w, h), KPP->icon, w / 2);
    break;
  }
  case KPTKeyTilt: {
    const CGFloat text = face.size.height * .84;
    KPCentredLabel(c, self.label, CGRectMake(text, face.origin.y, face.size.width - text - face.size.height * .3,
                                             face.size.height),
                   std::min<CGFloat>(15, face.size.height * .36), ink, UIFontWeightSemibold);
    break;
  }
  case KPTKeyPill:
    KPCentredLabel(c, self.label, face, std::min<CGFloat>(15, face.size.height * .36), ink, UIFontWeightSemibold);
    break;
  default: {
    const CGFloat size = round ? face.size.height * (self.label.length > 1 ? .3 : .44)
                               : std::min(face.size.height * .34, face.size.width * .24);
    KPCentredLabel(c, self.label, face, size, ink, UIFontWeightBold);
    break;
  }
  }
}
@end

// The floating stick's base and knob, drawn where the thumb landed while it's held.
@interface KartPadTouchStickArt : UIView
@property(nonatomic) BOOL knob;
@property(nonatomic) CGFloat unit;
@end

@implementation KartPadTouchStickArt
- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    self.opaque = NO;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.contentMode = UIViewContentModeRedraw;
  }
  return self;
}
- (void)drawRect:(CGRect)rect {
  (void)rect;
  CGContextRef c = UIGraphicsGetCurrentContext();
  KPUsePalette(self);
  const CGRect r = CGRectInset(self.bounds, 1, 1);
  if (self.knob) {
    KPTFace(c, r, r.size.height, NO, NO, NO, std::max<CGFloat>(2.5, self.unit * .9));
  } else {
    KPFill(c, r, KPP->well, r.size.height / 2);
    KPStroke(c, r, KPP->panelStroke, 1.25, r.size.height / 2);
  }
}
@end

typedef NS_ENUM(NSInteger, KPTFingerKind) { KPTFingerKey, KPTFingerItem, KPTFingerStick, KPTFingerBar, KPTFingerUnlock };

@interface KartPadTouchFinger : NSObject
@property(nonatomic) KPTFingerKind kind;
@property(nonatomic) uint16_t bits;
@property(nonatomic, weak) KartPadTouchKey *key;
@property(nonatomic) int aim, startAim;
@property(nonatomic) CGFloat startY, lastY;
@property(nonatomic) CFTimeInterval at;
// Item: held long enough to keep the item behind the kart; or the press that lets go of one kept.
@property(nonatomic) BOOL holding, releasing;
@end
@implementation KartPadTouchFinger
@end

@class KartPadSimpleTouchView;
static __weak KartPadSimpleTouchView *gKartPadSimpleTouch;
#if TARGET_OS_SIMULATOR
static int gKartPadSimpleTouchForcedView = -1;  // QA: a RaceView to show instead of the game's
#endif

@interface KartPadSimpleTouchView : UIView
- (void)raceViewChanged;
- (void)letGo;
- (NSString *)describe;
@end

@implementation KartPadSimpleTouchView {
  KartPadTouchKey *_pause, *_tiltKey, *_mode, *_a, *_b, *_drift, *_trick, *_item, *_driftA;
  KartPadTouchStickArt *_base, *_knob;
  NSArray<KartPadTouchKey *> *_keys;
  NSMapTable<UITouch *, KartPadTouchFinger *> *_fingers;
  RaceView _view;
  BOOL _manualRace, _aLocked, _itemKept, _tilt;
  NSUInteger _aGeneration, _itemGeneration;
  CGRect _stickZone;
  CGPoint _stickAnchor;
  UITouch *_stickTouch;
  int8_t _stickX, _stickY;
  uint16_t _stickDPad;  // in the menus the stick presses the D-pad
  CGFloat _unit, _radius, _alpha;
  CFTimeInterval _itemUntil, _aimUntil;
  int _aimHeld;
  SunPadInputState _sent;
  id _defaultsObserver;
  CADisplayLink *_wheelLink;
  UISelectionFeedbackGenerator *_tick;
}

- (instancetype)initWithFrame:(CGRect)frame {
  if ((self = [super initWithFrame:frame])) {
    self.backgroundColor = UIColor.clearColor;
    self.multipleTouchEnabled = YES;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _fingers = [NSMapTable weakToStrongObjectsMapTable];
    _view = gKartPadTouchRaceView.load(std::memory_order_relaxed);
    _tick = [UISelectionFeedbackGenerator new];
    _base = [KartPadTouchStickArt new];
    _knob = [KartPadTouchStickArt new];
    _knob.knob = YES;
    _base.hidden = _knob.hidden = YES;
    auto key = ^KartPadTouchKey *(KPTKeyKind kind, NSString *label, uint16_t bits) {
      KartPadTouchKey *k = [KartPadTouchKey new];
      k.kind = kind;
      k.label = label;
      k.bits = bits;
      [self addSubview:k];
      return k;
    };
    _b = key(KPTKeyRound, @"B", SunPadButtonB);
    _item = key(KPTKeyItem, @"Item", SunPadButtonL);
    _trick = key(KPTKeyPlain, @"Trick", SunPadButtonDpadUp);
    _drift = key(KPTKeyPlain, @"Drift", SunPadButtonR);
    _a = key(KPTKeyRound, @"A", SunPadButtonA);
    _a.primary = YES;
    _driftA = key(KPTKeySeam, @"Drift and A", SunPadButtonR | SunPadButtonA);
    _pause = key(KPTKeyPause, @"Pause", SunPadButtonStart);
    _tiltKey = key(KPTKeyTilt, @"Tilt", 0);
    _tiltKey.wheel = [KartPadTouchWheel new];
    [_tiltKey addSubview:_tiltKey.wheel];
    _mode = key(KPTKeyPill, @"Race", 0);
    _keys = @[_driftA, _pause, _tiltKey, _mode, _a, _drift, _trick, _item, _b];
    // The stick goes over the buttons, which it never reaches.
    [self addSubview:_base];
    [self addSubview:_knob];
    gKartPadSimpleTouch = self;
    __weak KartPadSimpleTouchView *weakSelf = self;
    _defaultsObserver = [NSNotificationCenter.defaultCenter addObserverForName:NSUserDefaultsDidChangeNotification
                                                                        object:nil
                                                                         queue:NSOperationQueue.mainQueue
                                                                    usingBlock:^(NSNotification *note) {
      (void)note;
      [weakSelf setNeedsLayout];
    }];
  }
  return self;
}

- (void)dealloc {
  [NSNotificationCenter.defaultCenter removeObserver:_defaultsObserver];
  [_wheelLink invalidate];
}

#pragma mark What the player is doing

- (RaceView)currentView {
#if TARGET_OS_SIMULATOR
  if (gKartPadSimpleTouchForcedView >= 0) return static_cast<RaceView>(gKartPadSimpleTouchForcedView);
#endif
  return _view;
}
// Race controls for a race, its start and a fall; menu controls otherwise. Unknown: the player picks.
- (BOOL)racing {
  const RaceView view = [self currentView];
  return view == RaceView::Unknown ? _manualRace : view != RaceView::Menus;
}
// Auto-accelerate holds A this race: A shows only for the countdown and after a fall.
- (BOOL)autoAccelerating {
  return gKartPadRaceAccelerate.load(std::memory_order_relaxed) && [self currentView] != RaceView::Unknown;
}
- (BOOL)aMoment {
  const RaceView view = [self currentView];
  return [self autoAccelerating] && (view == RaceView::Start || view == RaceView::Fall);
}

- (void)raceViewChanged {
  const RaceView was = [self currentView];
  _view = gKartPadTouchRaceView.load(std::memory_order_relaxed);
  const RaceView now = [self currentView];
  if (now == was) return;
  // A's own lock is for the race; it lets go for the menus, as accelerating by itself does. A kept
  // item is gone after a hit or a fall, and at the end of the race.
  if (now == RaceView::Menus || now == RaceView::Start || now == RaceView::Fall) _aLocked = NO;
  if (now != RaceView::Race && now != RaceView::Unknown) _itemKept = NO;
  [self setNeedsLayout];
  [self layoutIfNeeded];
  [self render];
}

#pragma mark Layout

// A frame measured from the safe area's bottom right (or bottom left, left-handed), in units.
- (CGRect)fromRight:(CGFloat)right bottom:(CGFloat)bottom width:(CGFloat)w height:(CGFloat)h safe:(CGRect)safe {
  const CGFloat u = _unit;
  CGRect r = CGRectMake(CGRectGetMaxX(safe) - (right + w) * u, CGRectGetMaxY(safe) - (bottom + h) * u, w * u, h * u);
  if (KartPadTouchLefty()) r.origin.x = CGRectGetMinX(safe) + CGRectGetMaxX(safe) - CGRectGetMaxX(r);
  return r;
}
- (CGRect)fromLeft:(CGFloat)left bottom:(CGFloat)bottom width:(CGFloat)w height:(CGFloat)h safe:(CGRect)safe {
  CGRect r = [self fromRight:0 bottom:bottom width:w height:h safe:safe];
  r.origin.x = CGRectGetMinX(safe) + left * _unit;
  if (KartPadTouchLefty()) r.origin.x = CGRectGetMinX(safe) + CGRectGetMaxX(safe) - CGRectGetMaxX(r);
  return r;
}

- (void)layoutSubviews {
  [super layoutSubviews];
  const CGRect safe = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
  SunPadSettings *settings = SunPadSettings.sharedSettings;
  KartPadMotionSteering *motion = KartPadMotionSteering.sharedSteering;
  // Sized to the shorter side, as on the phone page, up to an iPad's thumbs' reach.
  _unit = std::min<CGFloat>(std::min(self.bounds.size.width, self.bounds.size.height) / 100, 5.0) *
          settings.controlSizeScale;
  const CGFloat u = _unit;
  for (KartPadTouchKey *k in _keys) k.unit = u;
  _base.unit = _knob.unit = u;
  _tilt = motion.enabled;
  const BOOL racing = [self racing], lefty = KartPadTouchLefty();
  const BOOL hold = racing && ![self autoAccelerating], moment = racing && [self aMoment];

  // Top left: Pause; Tilt in a race; and the Race/Menus switch while KartPad can't read the race.
  const CGFloat bar = std::max<CGFloat>(40, u * 10), inset = 12;
  CGFloat x = CGRectGetMinX(safe) + inset;
  _pause.frame = CGRectMake(x, CGRectGetMinY(safe) + inset, bar, bar);
  x += bar + 8;
  _tiltKey.hidden = !racing || !motion.sensorAvailable;
  if (!_tiltKey.hidden) {
    _tiltKey.frame = CGRectMake(x, CGRectGetMinY(safe) + inset, bar * 2.1, bar);
    x += bar * 2.1 + 8;
  }
  _tiltKey.lit = _tilt;
  _tiltKey.accessibilityValue = _tilt ? @"On" : @"Off";
  _mode.hidden = [self currentView] != RaceView::Unknown;
  _mode.frame = CGRectMake(x, CGRectGetMinY(safe) + inset, bar * 2, bar);
  _mode.label = racing ? @"Menus" : @"Race";

  for (KartPadTouchKey *k in @[_a, _b, _drift, _trick, _item, _driftA]) k.hidden = YES;
  if (!racing) {
    // The menus: A and B; the stick, on the other side, presses the D-pad.
    _a.frame = [self fromRight:6 bottom:15 width:26 height:26 safe:safe];
    _b.frame = [self fromRight:34 bottom:5 width:18 height:18 safe:safe];
    _a.hidden = _b.hidden = NO;
  } else if (!hold) {
    // Auto-accelerate: Drift under the thumb, Trick over it, Item beside it (on the left with tilt)
    // and B over Item. A takes Drift's place for the countdown and after a fall.
    _drift.frame = [self fromRight:4 bottom:5 width:32 height:26 safe:safe];
    _a.frame = [self fromRight:6 bottom:5 width:28 height:28 safe:safe];
    _trick.frame = [self fromRight:4 bottom:34 width:32 height:15 safe:safe];
    _item.frame = _tilt ? [self fromLeft:5 bottom:5 width:22 height:34 safe:safe]
                        : [self fromRight:39 bottom:5 width:20 height:32 safe:safe];
    _b.frame = _tilt ? [self fromRight:39 bottom:5 width:17 height:17 safe:safe]
                     : [self fromRight:40.5 bottom:40 width:17 height:17 safe:safe];
    _drift.hidden = moment;
    _a.hidden = !moment;
    _trick.hidden = _item.hidden = _b.hidden = NO;
  } else {
    // A all race, beside Drift, with a seam that presses both.
    _drift.frame = [self fromRight:4 bottom:5 width:28 height:24 safe:safe];
    _a.frame = [self fromRight:34 bottom:5 width:24 height:24 safe:safe];
    _driftA.frame = [self fromRight:30 bottom:9 width:6 height:16 safe:safe];
    _trick.frame = [self fromRight:4 bottom:32 width:28 height:14 safe:safe];
    _b.frame = [self fromRight:38 bottom:32 width:16 height:16 safe:safe];
    _item.frame = _tilt ? [self fromLeft:5 bottom:5 width:22 height:34 safe:safe]
                        : [self fromRight:61 bottom:5 width:18 height:28 safe:safe];
    _drift.hidden = _a.hidden = _driftA.hidden = _trick.hidden = _item.hidden = _b.hidden = NO;
  }
  if (!racing) _itemKept = NO;
  _a.lit = _aLocked && racing;
  _item.lit = _itemKept;
  _item.label = _itemKept ? @"Held" : @"Item";

  // The stick: anywhere on the steering side below the top bar (not in a race with tilt). It shows
  // only while held.
  const BOOL stick = !racing || !_tilt;
  const CGFloat zoneWidth = self.bounds.size.width * (racing ? .42 : .5);
  const CGFloat top = CGRectGetMaxY(_pause.frame) + 4;
  _stickZone = stick ? CGRectMake(lefty ? self.bounds.size.width - zoneWidth : 0, top, zoneWidth,
                                  self.bounds.size.height - top)
                     : CGRectNull;
  // Item on the steering side, with tilt, keeps its place out of the stick's zone.
  if (racing && _tilt) _stickZone = CGRectNull;
  _radius = u * (racing ? 15 : 12);
  _base.bounds = CGRectMake(0, 0, _radius * 2 + u * 4, _radius * 2 + u * 4);
  _knob.bounds = CGRectMake(0, 0, u * 16, u * 16);
  if (CGRectIsNull(_stickZone) && _stickTouch) [self dropFinger:_stickTouch];

  // Fingers on controls that went away let go.
  for (UITouch *touch in _fingers.keyEnumerator.allObjects) {
    KartPadTouchFinger *finger = [_fingers objectForKey:touch];
    if (finger.key && finger.key.hidden) [self dropFinger:touch];
  }
  _alpha = std::clamp<CGFloat>(settings.controlOpacity * .85, .2, 1);
  for (UIView *v in self.subviews) v.alpha = _alpha;
  [self placeStick];
  [self updateWheelLink];
  [self render];
}

- (void)placeStick {
  _base.hidden = _knob.hidden = _stickTouch == nil;
  _base.center = _stickAnchor;
  _knob.center = CGPointMake(_stickAnchor.x + _stickX / 127.0 * _radius, _stickAnchor.y - _stickY / 127.0 * _radius);
}

// The Tilt button's wheel turns with the phone while tilt steers.
- (void)updateWheelLink {
  const BOOL turning = _tilt && !_tiltKey.hidden && !self.hidden && self.window != nil;
  if (turning && !_wheelLink) {
    _wheelLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(turnWheel)];
    _wheelLink.preferredFramesPerSecond = 30;
    [_wheelLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
  } else if (!turning && _wheelLink) {
    [_wheelLink invalidate];
    _wheelLink = nil;
  }
  if (!turning) _tiltKey.wheel.transform = CGAffineTransformIdentity;
}
- (void)turnWheel {
  _tiltKey.wheel.transform =
      CGAffineTransformMakeRotation(KartPadMotionSteering.sharedSteering.currentSteering * M_PI_2);
}
- (void)didMoveToWindow {
  [super didMoveToWindow];
  [self updateWheelLink];
}
- (void)setHidden:(BOOL)hidden {
  [super setHidden:hidden];
  [self updateWheelLink];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
  [super traitCollectionDidChange:previous];
  for (UIView *v in self.subviews) [v setNeedsDisplay];
  [_tiltKey.wheel setNeedsDisplay];
}

#pragma mark Touch

- (KartPadTouchKey *)keyAt:(CGPoint)p {
  for (KartPadTouchKey *k in _keys)
    if (!k.hidden && CGRectContainsPoint(CGRectInset(k.frame, -_unit, -_unit), p)) return k;
  return nil;
}
- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)event {
  (void)event;
  if (self.hidden || self.alpha < .01) return NO;
  return [self keyAt:p] != nil || CGRectContainsPoint(_stickZone, p);
}
// The stick in the menus: pushed past half way it presses the D-pad its way, and keeps it pressed
// until it's nearly back or clearly another way.
- (uint16_t)dpadFromStick {
  const CGFloat x = _stickX / 127.0, y = _stickY / 127.0, m = std::hypot(x, y);
  if (m < (_stickDPad ? .3 : .5)) return 0;
  const uint16_t way = std::fabs(x) > std::fabs(y) ? (x > 0 ? SunPadButtonDpadRight : SunPadButtonDpadLeft)
                                                  : (y > 0 ? SunPadButtonDpadUp : SunPadButtonDpadDown);
  if (_stickDPad && way != _stickDPad) {
    const CGFloat along = _stickDPad == SunPadButtonDpadRight ? x : _stickDPad == SunPadButtonDpadLeft ? -x
                        : _stickDPad == SunPadButtonDpadUp ? y : -y;
    if (along >= m * .6) return _stickDPad;
  }
  return way;
}
- (int)aimOn:(KartPadTouchKey *)item at:(CGPoint)p {
  const CGFloat share = (p.y - item.frame.origin.y) / item.frame.size.height;
  return share < .32 ? 1 : share > .68 ? -1 : 0;
}
- (int)flickAim:(KartPadTouchFinger *)finger at:(CGPoint)p {
  const CGFloat dy = p.y - finger.startY;
  if (std::fabs(dy) < _unit * 5) return finger.startAim;
  return dy < 0 ? 1 : -1;
}

// A in a race shown all race (Auto-accelerate off, or the race unreadable): held a second it keeps
// accelerating, with Touch auto-accelerate on; a tap while it does stops it. Otherwise it's just A.
- (BOOL)pressA {
  if (![self racing] || _a.hidden || [self aMoment]) return YES;
  if (_aLocked) {
    _aLocked = NO;
    return NO;
  }
  if (!KartPadAutoAccelerateEnabled()) return YES;
  const NSUInteger generation = ++_aGeneration;
  __weak KartPadSimpleTouchView *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kKPTALock * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    KartPadSimpleTouchView *strongSelf = weakSelf;
    if (strongSelf == nil || strongSelf->_aGeneration != generation) return;
    [strongSelf lockAIfHeld];
  });
  return YES;
}
- (void)lockAIfHeld {
  for (KartPadTouchFinger *finger in _fingers.objectEnumerator)
    if (finger.bits & SunPadButtonA) {
      _aLocked = YES;
      [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
      [self render];
      return;
    }
}

// Item: a tap uses the item (thrown forward from Item's top or a flick up, back from its bottom or a
// flick down). Held a moment, the item stays held behind the kart after the thumb lifts, for the
// thumb to go back to Drift; a flick on the way off throws it instead. The next press throws a kept
// item, aimed the same way, or lets go of it. A hit, a fall or the race's end lets go of it too.
- (void)pressItem:(KartPadTouchFinger *)finger {
  const NSUInteger generation = ++_itemGeneration;
  if (_itemKept) {
    finger.releasing = YES;
    return;
  }
  __weak KartPadSimpleTouchView *weakSelf = self;
  __weak KartPadTouchFinger *weakFinger = finger;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kKPTItemHold * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    KartPadSimpleTouchView *strongSelf = weakSelf;
    KartPadTouchFinger *held = weakFinger;
    if (strongSelf == nil || held == nil || strongSelf->_itemGeneration != generation || ![strongSelf racing]) return;
    // From here only a flick throws it: the aim starts again from where the thumb is.
    held.holding = YES;
    held.aim = held.startAim = 0;
    held.key.aim = 0;
    held.startY = held.lastY;
    held.key.lit = YES;
    [strongSelf->_tick selectionChanged];
  });
}

- (void)pressKey:(KartPadTouchKey *)key touch:(UITouch *)touch at:(CGPoint)p {
  KartPadTouchFinger *finger = [KartPadTouchFinger new];
  finger.key = key;
  finger.bits = key.bits;
  finger.at = CACurrentMediaTime();
  if (key == _mode || key == _tiltKey) {
    finger.kind = KPTFingerBar;
    finger.bits = 0;
    key.pressed = YES;
  } else if (key == _item) {
    finger.kind = KPTFingerItem;
    finger.aim = finger.startAim = [self aimOn:key at:p];
    finger.startY = finger.lastY = p.y;
    key.aim = finger.aim;
    [self pressItem:finger];
  } else if ((key.bits & SunPadButtonA) && ![self pressA]) {
    finger.kind = KPTFingerUnlock;
    finger.bits = 0;
  } else {
    finger.kind = KPTFingerKey;
  }
  [_fingers setObject:finger forKey:touch];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  (void)event;
  for (UITouch *touch in touches) {
    const CGPoint p = [touch locationInView:self];
    KartPadTouchKey *key = [self keyAt:p];
    if (key) {
      [self pressKey:key touch:touch at:p];
    } else if (!_stickTouch && CGRectContainsPoint(_stickZone, p)) {
      KartPadTouchFinger *finger = [KartPadTouchFinger new];
      finger.kind = KPTFingerStick;
      [_fingers setObject:finger forKey:touch];
      _stickTouch = touch;
      _stickAnchor = p;
      _stickX = _stickY = 0;
      _stickDPad = 0;
      [_tick prepare];
      [self placeStick];
    }
  }
  [self render];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  (void)event;
  for (UITouch *touch in touches) {
    KartPadTouchFinger *finger = [_fingers objectForKey:touch];
    if (!finger) continue;
    const CGPoint p = [touch locationInView:self];
    switch (finger.kind) {
    case KPTFingerStick: {
      CGFloat dx = p.x - _stickAnchor.x, dy = p.y - _stickAnchor.y;
      const CGFloat d = std::hypot(dx, dy);
      if (d > _radius) dx *= _radius / d, dy *= _radius / d;
      _stickX = (int8_t)std::lround(dx / _radius * 127);
      _stickY = (int8_t)std::lround(-dy / _radius * 127);
      if (![self racing]) {
        const uint16_t way = [self dpadFromStick];
        if (way && way != _stickDPad) [_tick selectionChanged];
        _stickDPad = way;
      }
      [self placeStick];
      break;
    }
    case KPTFingerItem: {
      // Held until let go, wherever the thumb slides; sliding only aims it. Once it's holding, the
      // aim is measured from where the thumb was then.
      finger.lastY = p.y;
      const int aim = [self flickAim:finger at:p];
      finger.aim = aim;
      finger.key.aim = aim;
      break;
    }
    case KPTFingerKey: {
      // A thumb slides from one button to the next (not onto Item, Pause or the bar's buttons).
      KartPadTouchKey *key = [self keyAt:p];
      if (!key || key == finger.key || key == _item || key == _mode || key == _tiltKey || key == _pause ||
          finger.key == _pause)
        break;
      if ((key.bits & SunPadButtonA) && !(finger.bits & SunPadButtonA) && ![self pressA]) {
        finger.kind = KPTFingerUnlock;
        finger.bits = 0;
      } else {
        finger.bits = key.bits;
      }
      finger.key = key;
      break;
    }
    default: break;
    }
  }
  [self render];
}

- (void)liftTouches:(NSSet<UITouch *> *)touches ended:(BOOL)ended {
  for (UITouch *touch in touches) {
    KartPadTouchFinger *finger = [_fingers objectForKey:touch];
    if (!finger) continue;
    const CGPoint p = [touch locationInView:self];
    if (finger.kind == KPTFingerBar) {
      [_fingers removeObjectForKey:touch];
      finger.key.pressed = NO;
      if (ended && CGRectContainsPoint(CGRectInset(finger.key.frame, -_unit, -_unit), p)) {
        if (finger.key == _tiltKey) {
          // Turning tilt on takes the way the phone is held now as straight.
          KartPadMotionSteering *motion = KartPadMotionSteering.sharedSteering;
          motion.enabled = !motion.enabled;
          [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        } else {
          _manualRace = !_manualRace;
          _aLocked = NO;
        }
        [self setNeedsLayout];
      }
      continue;
    }
    // A quick flick may end without a move.
    if (finger.kind == KPTFingerItem && ended) finger.aim = [self flickAim:finger at:p];
    [self dropFinger:touch];
  }
  [self render];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  (void)event;
  [self liftTouches:touches ended:YES];
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
  (void)event;
  [self liftTouches:touches ended:NO];
}

- (void)dropFinger:(UITouch *)touch {
  KartPadTouchFinger *finger = [_fingers objectForKey:touch];
  if (!finger) return;
  [_fingers removeObjectForKey:touch];
  if (finger.kind == KPTFingerStick) {
    _stickTouch = nil;
    _stickX = _stickY = 0;
    _stickDPad = 0;
    [self placeStick];
  } else if (finger.kind == KPTFingerItem) {
    ++_itemGeneration;
    finger.key.aim = 0;
    if (finger.holding && finger.aim == 0 && [self racing]) {
      // Kept behind the kart: Item stays pressed.
      _itemKept = YES;
      return;
    }
    if (finger.releasing) _itemKept = NO;
    // Item stays pressed long enough for the game to see it, and a held item goes where it was
    // aimed when it's let go.
    const CFTimeInterval now = CACurrentMediaTime();
    _itemUntil = std::max(_itemUntil, finger.at + kKPTItemMin);
    if (finger.aim) {
      _aimHeld = finger.aim;
      _aimUntil = std::max(now, _itemUntil) + kKPTAimAfter;
    }
    const CFTimeInterval until = std::max(_itemUntil, _aimUntil);
    if (until > now) {
      __weak KartPadSimpleTouchView *weakSelf = self;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((until - now + .01) * NSEC_PER_SEC)),
                     dispatch_get_main_queue(), ^{ [weakSelf render]; });
    }
  } else if (finger.bits & SunPadButtonA) {
    ++_aGeneration;
  }
}

// Every finger and lock lets go: the settings panel, HOME, a controller or a hidden layer.
- (void)letGo {
  [_fingers removeAllObjects];
  _stickTouch = nil;
  _stickX = _stickY = 0;
  _stickDPad = 0;
  _aLocked = _itemKept = NO;
  ++_aGeneration;
  ++_itemGeneration;
  _itemUntil = _aimUntil = 0;
  _item.aim = 0;
  [self placeStick];
  for (KartPadTouchKey *k in _keys) k.pressed = NO;
  _a.lit = _item.lit = NO;
  _item.label = @"Item";
  _sent = {};
  [[SunPadInputMixer sharedMixer] clearInputFromTouch:YES];
}

#pragma mark Input

- (void)render {
  if (self.hidden) return;
  const CFTimeInterval now = CACurrentMediaTime();
  uint16_t pressed = 0;
  int aim = 0;
  BOOL holding = NO;
  for (KartPadTouchFinger *finger in _fingers.objectEnumerator) {
    pressed |= finger.bits;
    if (finger.kind == KPTFingerItem) {
      if (finger.aim) aim = finger.aim;
      holding |= finger.holding || finger.releasing;
    }
  }
  if (now < _itemUntil || _itemKept) pressed |= SunPadButtonL;
  if (!aim && now < _aimUntil) aim = _aimHeld;
  const BOOL racing = [self racing];
  if (!racing) pressed |= _stickDPad;
  uint16_t held = pressed;
  // A's lock holds it; braking (B without A) lets go of it meanwhile, to brake and reverse.
  if (_aLocked && racing) {
    held |= SunPadButtonA;
    if ((pressed & SunPadButtonB) && !(pressed & SunPadButtonA)) held &= ~SunPadButtonA;
  }
  _a.lit = _aLocked && racing;
  _item.lit = _itemKept || holding;
  _item.label = _itemKept ? @"Held" : @"Item";
  for (KartPadTouchKey *k in _keys) {
    if (k.kind == KPTKeySeam || k == _mode || k == _tiltKey) continue;
    BOOL down = (pressed & k.bits) != 0 && !(k == _a && _a.lit);
    if (k == _item) down = NO;
    for (KartPadTouchFinger *finger in _fingers.objectEnumerator)
      if (finger.key == k && finger.kind != KPTFingerBar) down = YES;
    k.pressed = down;
  }

  SunPadInputState state{};
  state.buttons = held;
  if (racing) {
    state.stickX = _stickX;
    state.stickY = aim ? (int8_t)(aim * 127) : _stickY;
  }
  state.triggerL = (held & SunPadButtonL) ? 255 : 0;
  state.triggerR = (held & SunPadButtonR) ? 255 : 0;
  state.connected = 1;
  if (std::memcmp(&state, &_sent, sizeof state) == 0) return;
  _sent = state;
  [[SunPadInputMixer sharedMixer] setInputState:state fromTouch:YES];
}

- (NSString *)describe {
  static const char *names[] = {"menus", "start", "race", "unknown", "fall", "hit"};
  NSMutableString *line = [NSMutableString stringWithFormat:@"touch: view=%s racing=%d tilt=%d lefty=%d hidden=%d unit=%.2f kept=%d",
                                                            names[static_cast<int>([self currentView])], [self racing],
                                                            _tilt, KartPadTouchLefty(), self.hidden, _unit, _itemKept];
  for (KartPadTouchKey *v in _keys)
    if (!v.hidden) {
      const CGRect r = v.frame;
      [line appendFormat:@"\n  %@ at %.0f,%.0f %.0fx%.0f", v.label, r.origin.x, r.origin.y, r.size.width, r.size.height];
    }
  if (!CGRectIsNull(_stickZone)) [line appendFormat:@"\n  stick zone %@", NSStringFromCGRect(_stickZone)];
  return line;
}
@end

// Called on the game thread when local player 1's race view changes.
static void KartPadSimpleTouchRaceViewChanged() {
  dispatch_async(dispatch_get_main_queue(), ^{ [gKartPadSimpleTouch raceViewChanged]; });
}

#if TARGET_OS_SIMULATOR
// QA (KartPadScreensQA.inc.mm): show the controls for a view without playing to it, and list them.
extern "C" void KartPadSimpleTouchForceView(int view) {
  dispatch_async(dispatch_get_main_queue(), ^{
    gKartPadSimpleTouchForcedView = view;
    [gKartPadSimpleTouch letGo];
    [gKartPadSimpleTouch setNeedsLayout];
    [gKartPadSimpleTouch layoutIfNeeded];
  });
}
extern "C" NSString *KartPadSimpleTouchDescribe(void) {
  return gKartPadSimpleTouch ? [gKartPadSimpleTouch describe] : @"touch: no simple layer";
}
#endif
