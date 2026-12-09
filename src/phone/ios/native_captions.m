#import <UIKit/UIKit.h>
#import <CoreText/CoreText.h>
#include "phone/ios/native_captions.h"
#include "platform/plat.h"

static UIColor *captionColor(uint32_t color) {
  return [UIColor colorWithRed:((color >> 16) & 255) / 255.0
                         green:((color >> 8) & 255) / 255.0
                          blue:(color & 255) / 255.0
                         alpha:(color >> 24) / 255.0];
}

static UIFont *captionFont(const char *file, CGFloat size, int italic, int bold) {
  static NSMutableDictionary<NSString *, NSString *> *names;
  if (!names) names = [NSMutableDictionary new];
  NSString *key = file ? @(file) : @"";
  NSString *name = names[key];
  if (!name) {
    NSString *path = [NSString stringWithFormat:@"%s/fonts/%@.ttf", plat_asset_dir(), key];
    NSURL *url = [NSURL fileURLWithPath:path];
    CGDataProviderRef provider = CGDataProviderCreateWithURL((__bridge CFURLRef)url);
    CGFontRef font = provider ? CGFontCreateWithDataProvider(provider) : NULL;
    name = font ? CFBridgingRelease(CGFontCopyPostScriptName(font)) : @"";
    if (font) CGFontRelease(font);
    if (provider) CGDataProviderRelease(provider);
    if (name.length) CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url, kCTFontManagerScopeProcess, NULL);
    names[key] = name ?: @"";
  }
  UIFont *font = [UIFont fontWithName:name size:size] ?: [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
  UIFontDescriptorSymbolicTraits traits = font.fontDescriptor.symbolicTraits;
  if (italic) traits |= UIFontDescriptorTraitItalic;
  if (bold) traits |= UIFontDescriptorTraitBold;
  UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:traits];
  return descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : font;
}

@interface SBCaptionImageLayer : CALayer
@property(nonatomic) uint64_t imageID;
@property(nonatomic) int imageKind;
@end
@implementation SBCaptionImageLayer
@end

@interface SBCaptionLabel : UILabel
@property(nonatomic, copy) NSString *cue;
@property(nonatomic, copy) NSString *fontFile;
@property(nonatomic) CGFloat cueSize, availableWidth;
@property(nonatomic) CGSize measured;
@property(nonatomic) uint32_t fillColor, borderColor;
@property(nonatomic) int traits, alignment;
@end
@implementation SBCaptionLabel
@end

@interface SBCaptionsView : UIView
- (void)refresh:(int)controls;
- (void)render:(const SBPlayerCaption *)caption;
@end

static void captionEmit(void *context, const SBPlayerCaption *caption) {
  [(__bridge SBCaptionsView *)context render:caption];
}

@implementation SBCaptionsView {
  NSMutableArray<SBCaptionImageLayer *> *images;
  NSMutableArray<SBCaptionLabel *> *labels;
  NSUInteger imageCount, labelCount;
}
- (instancetype)init {
  if ((self = [super initWithFrame:CGRectZero])) {
    images = [NSMutableArray new];
    labels = [NSMutableArray new];
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.clipsToBounds = YES;
  }
  return self;
}
- (void)refresh:(int)controls {
  if (CGRectIsEmpty(self.bounds)) return;
  imageCount = 0;
  labelCount = 0;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  sb_player_captions(controls, captionEmit, (__bridge void *)self);
  while (images.count > imageCount) { [images.lastObject removeFromSuperlayer]; [images removeLastObject]; }
  for (NSUInteger i = labelCount; i < labels.count; i++) labels[i].hidden = YES;
  [CATransaction commit];
}
- (void)render:(const SBPlayerCaption *)caption {
  if (caption->kind == SB_CAPTION_TEXT) [self renderText:caption];
  else [self renderImage:caption];
}
- (void)renderImage:(const SBPlayerCaption *)caption {
  int channels = caption->kind == SB_CAPTION_ALPHA ? 1 : 4;
  int w = caption->width, h = caption->height;
  if (!caption->pixels || w <= 0 || h <= 0 || w > 4096 || h > 4096) return;
  SBCaptionImageLayer *layer;
  if (imageCount < images.count) layer = images[imageCount];
  else {
    layer = [SBCaptionImageLayer layer];
    layer.imageKind = -1;
    [images addObject:layer];
    [self.layer addSublayer:layer];
  }
  imageCount++;
  if (layer.imageKind != caption->kind || layer.imageID != caption->bitmap_id) {
    size_t stride = (size_t)w * channels;
    NSData *data = [NSData dataWithBytes:caption->pixels length:stride * h];
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGColorSpaceRef space = channels == 4 ? CGColorSpaceCreateDeviceRGB() : NULL;
    CGImageRef image = provider ? CGImageCreate(w, h, 8, channels * 8, stride, space,
          channels == 4 ? (kCGImageAlphaLast | kCGBitmapByteOrder32Big) : kCGImageAlphaOnly,
          provider, NULL, true, kCGRenderingIntentDefault) : NULL;
    layer.contents = nil;
    layer.mask = nil;
    layer.backgroundColor = nil;
    if (image && channels == 1) {
      CALayer *mask = [CALayer layer];
      mask.contents = (__bridge id)image;
      layer.mask = mask;
    } else if (image) layer.contents = (__bridge id)image;
    if (image) CGImageRelease(image);
    if (space) CGColorSpaceRelease(space);
    if (provider) CGDataProviderRelease(provider);
    layer.imageKind = caption->kind;
    layer.imageID = caption->bitmap_id;
  }
  layer.frame = CGRectMake(caption->x * self.bounds.size.width, caption->y * self.bounds.size.height,
                           caption->w * self.bounds.size.width, caption->h * self.bounds.size.height);
  if (layer.mask) {
    layer.backgroundColor = captionColor(caption->color).CGColor;
    layer.mask.frame = layer.bounds;
  }
}
- (void)renderText:(const SBPlayerCaption *)caption {
  NSString *text = caption->text ? @(caption->text) : nil;
  if (!text.length) return;
  SBCaptionLabel *label;
  if (labelCount < labels.count) label = labels[labelCount];
  else {
    label = [SBCaptionLabel new];
    label.numberOfLines = 0;
    label.layer.cornerRadius = 4;
    label.clipsToBounds = YES;
    [labels addObject:label];
    [self addSubview:label];
  }
  labelCount++;
  label.hidden = NO;
  const int align = caption->alignment;
  const int traits = (caption->italic ? 1 : 0) | (caption->bold ? 2 : 0);
  const CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
  const CGFloat fontSize = MAX(10, caption->font_size * height);
  const CGFloat maxWidth = MAX(16, caption->w * width);
  NSString *fontFile = caption->font ? @(caption->font) : @"";
  if (![label.cue isEqualToString:text] || ![label.fontFile isEqualToString:fontFile] ||
      label.cueSize != fontSize || label.availableWidth != maxWidth || label.traits != traits ||
      label.fillColor != caption->color || label.borderColor != caption->outline || label.alignment != align) {
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.alignment = align % 3 == 1 ? NSTextAlignmentLeft : align % 3 == 0 ? NSTextAlignmentRight : NSTextAlignmentCenter;
    paragraph.lineBreakMode = NSLineBreakByWordWrapping;
    label.attributedText = [[NSAttributedString alloc] initWithString:text attributes:@{
      NSFontAttributeName: captionFont(caption->font, fontSize, caption->italic, caption->bold),
      NSForegroundColorAttributeName: captionColor(caption->color),
      NSStrokeColorAttributeName: captionColor(caption->outline),
      NSStrokeWidthAttributeName: @(-3.5),
      NSParagraphStyleAttributeName: paragraph
    }];
    label.measured = [label sizeThatFits:CGSizeMake(maxWidth, CGFLOAT_MAX)];
    label.cue = text;
    label.fontFile = fontFile;
    label.cueSize = fontSize;
    label.availableWidth = maxWidth;
    label.traits = traits;
    label.fillColor = caption->color;
    label.borderColor = caption->outline;
    label.alignment = align;
  }
  label.backgroundColor = [UIColor colorWithWhite:0 alpha:caption->background];
  CGFloat w = MIN(maxWidth, ceil(label.measured.width) + 8), h = ceil(label.measured.height) + 2;
  CGFloat x = caption->x * width - (align % 3 == 1 ? 0 : align % 3 == 0 ? w : w / 2);
  CGFloat y = caption->y * height - (align >= 7 ? 0 : align >= 4 ? h / 2 : h);
  label.frame = CGRectMake(x, y, w, h);
}
@end

UIView *ios_captions_create(void) {
  SBCaptionsView *view = [SBCaptionsView new];
  view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  return view;
}

void ios_captions_update(UIView *view, int controls) {
  [(SBCaptionsView *)view refresh:controls];
}
