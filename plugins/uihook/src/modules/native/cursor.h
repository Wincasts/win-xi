// The cursor: the game's cursor drawn with another picture, the menus' hand cursor, the party list's and the arrow
// over a target alike. They are all one 64x64 texture (C4DDAEB2), six cells of a right-pointing triangle that each
// draws in turn, turned by the corners it is drawn to; a picture of the same cells at any size is drawn in its place
// by the skin's swap (skinmodule.h), ahead of a skin's own picture for it, with a skin or without one.
//
//   /uihook cursor <style>                          <install>\addons\libs\winxi\assets\cursors\<style>.png drawn
//   /uihook cursor off                              the game's own (or the skin's, where it has one)
//   /uihook cursor color <target|sub> <RRGGBB|off>  the colour the cursor is seen in, on its white
//   /uihook cursor arrows on|off                    off: the two arrows over the world not drawn at all
//   /uihook cursor scale <50-200>                   the two arrows over the world that percentage of their size
//   /uihook cursor                                  what is loaded, and how many draws it has made
//
// Any of them may end in quiet, to say nothing where it went as asked (an addon giving them again as it loads).
//
// The game colours the cursor by its vertices and draws it at twice that colour (modulate 2x): the main target's
// arrow and the menus' cursor in 808080 (white as the art is), the sub-target's arrow in 4040D0 (blue), D04040 (red)
// or D0D040 (yellow) by its range. target is drawn in place of 808080, sub in place of 4040D0; red and yellow are
// left. A colour is given as it is to be seen on white, so half of it goes into the vertices; their alpha the game's.
#pragma once
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include <math.h>
#include <vector>
#include "skin.h"

#define CURSOR_HASH 0xC4DDAEB2u      // the game's cursor texture, as the census names it
#define CURSOR_TARGET 0x808080u      // the main target's arrow and the menus' cursor
#define CURSOR_SUB 0x4040D0u         // the sub-target's arrow, in range (blue)
#define CURSOR_FACTOR 4.0f           // the pictures are the game's atlas at four times its size
#define CURSOR_NAME 32               // the longest style name
#define CURSOR_LOD_BIAS -0.5f       // the cursor's picture drawn half a level finer than its size asks: smooth, not soft
#define CURSOR_SCALE_MIN 50          // /uihook cursor scale, percent
#define CURSOR_SCALE_MAX 200

// A style's name: 1 to CURSOR_NAME of a-z, 0-9, - and _, so it can only name a file in the cursors folder
inline bool CursorStyleName(const char* name) {
    if (!name) return false;
    size_t n=0;
    for (;name[n];n++) {
        const char c=name[n];
        if (!((c>='a' && c<='z') || (c>='0' && c<='9') || c=='-' || c=='_') || n>=CURSOR_NAME) return false;
    }
    return n>0;
}
// A colour as seen, made what goes into the vertices: each channel halved, rounded up (FF to 80, as the game's white)
inline uint32_t CursorHalf(uint32_t rgb) {
    uint32_t out=0;
    for (int shift=0;shift<24;shift+=8) out|=((((rgb>>shift)&0xff)+1)/2)<<shift;
    return out;
}
// RRGGBB (a # before it allowed), as RGB; false for anything else
inline bool CursorParseColour(const char* text,uint32_t& rgb) {
    if (!text) return false;
    if (*text=='#') text++;
    if (strlen(text)!=6) return false;
    for (const char* c=text;*c;c++) if (!((*c>='0' && *c<='9') || (*c>='a' && *c<='f') || (*c>='A' && *c<='F'))) return false;
    rgb=static_cast<uint32_t>(strtoul(text,nullptr,16));
    return true;
}
// The colours chosen, [0] target and [1] sub, each on or left as the game's
struct CursorTint {
    bool on[2]={};
    uint32_t seen[2]={};      // RGB as given
};
inline const uint32_t CursorGameColour[2]={CURSOR_TARGET,CURSOR_SUB};
// The tint as the skin's colour rules for the cursor's picture (SkinRecolour): each game colour chosen drawn as half
// the colour given, the vertices' alpha kept
inline std::vector<SkinColour> CursorColours(const CursorTint& tint) {
    std::vector<SkinColour> rules;
    for (int i=0;i<2;i++) if (tint.on[i]) {
        SkinColour c; c.from=CursorGameColour[i]; c.to=CursorHalf(tint.seen[i]); c.alpha=false;
        rules.push_back(c);
    }
    return rules;
}

// /uihook cursor's words, as asked: what to do and with what; why says what was not understood
enum CursorVerb { CURSOR_STATUS, CURSOR_LOAD, CURSOR_OFF, CURSOR_COLOUR, CURSOR_ARROWS, CURSOR_SCALE, CURSOR_BAD };
struct CursorRequest {
    CursorVerb verb=CURSOR_BAD;
    char style[CURSOR_NAME+1]={};
    int which=-1;          // colour: 0 target, 1 sub
    bool on=false;         // colour: a colour given (not off); arrows: on
    uint32_t rgb=0;        // colour: as given
    int percent=100;       // scale
    bool quiet=false;
    const char* why="";
};
inline CursorRequest CursorParse(const char* args) {
    CursorRequest r;
    char words[5][40]={};
    int n=0;
    for (const char* at=args ? args : "";*at && n<5;) {
        while (*at==' ' || *at=='\t') at++;
        if (!*at) break;
        size_t length=0;
        while (at[length] && at[length]!=' ' && at[length]!='\t') length++;
        if (length>=sizeof(words[0])) { r.why="a word too long"; return r; }
        memcpy(words[n++],at,length); at+=length;
        if (n==5 && *at) { while (*at==' ' || *at=='\t') at++; if (*at) { r.why="too many words"; return r; } }
    }
    if (n>0 && !_stricmp(words[n-1],"quiet")) { r.quiet=true; n--; }
    if (n==0) { r.verb=CURSOR_STATUS; return r; }
    if (!_stricmp(words[0],"off")) { r.verb=n==1 ? CURSOR_OFF : CURSOR_BAD; if (n!=1) r.why="off takes nothing after it"; return r; }
    if (!_stricmp(words[0],"color") || !_stricmp(words[0],"colour")) {
        if (n!=3) { r.why="color <target|sub> <RRGGBB|off>"; return r; }
        if (!_stricmp(words[1],"target")) r.which=0; else if (!_stricmp(words[1],"sub")) r.which=1;
        else { r.why="color is for target or sub"; return r; }
        if (!_stricmp(words[2],"off")) r.on=false;
        else if (CursorParseColour(words[2],r.rgb)) r.on=true;
        else { r.why="a colour is RRGGBB, or off"; return r; }
        r.verb=CURSOR_COLOUR; return r;
    }
    if (!_stricmp(words[0],"arrows")) {
        if (n!=2 || (_stricmp(words[1],"on") && _stricmp(words[1],"off"))) { r.why="arrows on|off"; return r; }
        r.on=!_stricmp(words[1],"on"); r.verb=CURSOR_ARROWS; return r;
    }
    if (!_stricmp(words[0],"scale")) {
        bool digits=n==2 && words[1][0] && strlen(words[1])<=3;
        for (const char* c=words[1];digits && *c;c++) if (*c<'0' || *c>'9') digits=false;
        const int percent=digits ? atoi(words[1]) : 0;
        if (percent<CURSOR_SCALE_MIN || percent>CURSOR_SCALE_MAX) { r.why="scale 50 to 200"; return r; }
        r.percent=percent; r.verb=CURSOR_SCALE; return r;
    }
    if (n!=1 || !CursorStyleName(words[0])) { r.why="a style's name is a-z, 0-9, - and _"; return r; }
    memcpy(r.style,words[0],strlen(words[0])+1);
    r.verb=CURSOR_LOAD; return r;
}
// A size the game gives the arrow's sprite (a float's bits, 1.0 as the game has it) at percent of it
inline uint32_t CursorScaled(uint32_t bits,int percent) {
    if (percent==100) return bits;
    float value; memcpy(&value,&bits,4);
    value*=static_cast<float>(percent)/100.0f;
    memcpy(&bits,&value,4);
    return bits;
}
// The size of the cursor's picture to draw with where a texel of its first size covers pixels pixels: the smallest
// at least a quarter finer than the screen (CURSOR_DENSITY), drawn filtered alone, which is the sharpest that stays
// smooth; the largest where none is, and its smaller levels with it (levels) only where it is more than
// CURSOR_LEVELS times as fine (one picture alone, drawn small)
#define CURSOR_DENSITY 1.25f
#define CURSOR_LEVELS 2.2f
inline const SkinSize* CursorChoose(const SkinTexture& t,float pixels,bool& levels) {
    levels=false;
    if (t.sizes.empty()) return nullptr;
    auto density=[&](const SkinSize& z) { return pixels>0 ? z.factor/t.sizes.front().factor/pixels : 1.0f; };
    const SkinSize* best=&t.sizes.back();
    for (auto& z:t.sizes) if (density(z)>=CURSOR_DENSITY) { best=&z; break; }
    levels=density(*best)>CURSOR_LEVELS;
    return best;
}
// How many pixels a texel covers in a draw whose first three corners span dx by dy pixels and du by dv texels: by
// their areas, so the cursor turned on its side (its width along the texture's height) measures the same
inline float CursorPixels(float dx,float dy,float du,float dv,float fallback) {
    const float texels=du*dv,pixels=dx*dy;
    return texels>0.25f && pixels>0 ? sqrtf(pixels/texels) : fallback;
}
