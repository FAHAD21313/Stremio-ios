#ifndef SB_IOS_NATIVE_AVATAR_H
#define SB_IOS_NATIVE_AVATAR_H
#include <stdint.h>
#include <CoreGraphics/CoreGraphics.h>

CGImageRef sb_profile_image_create(uint32_t seed, int palette, int pixels, int detail) CF_RETURNS_RETAINED;

#endif
