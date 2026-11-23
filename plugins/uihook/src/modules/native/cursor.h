// The cursor: the game's cursor drawn with another picture, the menus' hand cursor, the party list's and the arrow
// over a target alike. They are all one 64x64 texture (C4DDAEB2), six cells of a right-pointing triangle that each
// draws in turn, turned by the corners it is drawn to; a picture of the same cells at any size is drawn in its place
// by the skin's swap (skinmodule.h), ahead of a skin's own picture for it, with a skin or without one.
//
//   /uihook cursor <name>                           <install>\addons\libs\winxi\assets\cursors\<name>.png drawn
//   /uihook cursor off                              the game's own (or the skin's, where it has one)
//   /uihook cursor color <target|sub> <RRGGBB|off>  the colour the cursor is seen in, on its white
//   /uihook cursor arrows on|off                    off: the two arrows over the world not drawn at all
//   /uihook cursor scale <50-200>                   the two arrows over the world that percentage of their size
//   /uihook cursor                                  what is loaded, and how many draws it has made
//
// Any of them may end in quiet, to say nothing where it went as asked (an addon giving them again as it loads).
//
// A name is a style (fang: its plain art) or a style and a palette (fang-gold: coloured art). Its loop may be longer
// than the game's six cells: up to four sheets, each a whole atlas of the six, <name>.png, <name>.2.png, <name>.3.png
// and <name>.4.png (as many as are there one after another), each at its sizes (<name>.2@1.png ...). The game plays
// its six cells and starts again; each time a cursor's cells start again, the next sheet is drawn, so the loop is six
// cells a sheet. A coloured name's style's plain art (fang for fang-gold), where it is there, draws the sub-target's
// arrow, so its range colour reads true; the coloured art everything drawn in 808080.
//
// The game colours the cursor by its vertices and draws it at twice that colour (modulate 2x): the main target's
// arrow and the menus' cursor in 808080 (white as the art is), the sub-target's arrow in 4040D0 (blue), D04040 (red)
// or D0D040 (yellow) by its range. target is drawn in place of 808080, sub in place of 4040D0; red and yellow are
// left. A colour is given as it is to be seen on white, so half of it goes into the vertices; their alpha the game's.
#pragma once
#include <stdint.h>
#include <stdio.h>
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

#define CURSOR_SHEETS 4              // a name's sheets at most: a loop of 24 cells
#define CURSOR_CELLS 6               // the game's cells, one atlas
#define CURSOR_RATE 15.0             // the cells the game draws a second, for a draw known to no stream
#define CURSOR_STREAMS 8             // cursors followed at once
#define CURSOR_IDLE 30               // frames a cursor may go undrawn and keep its place in its loop
#define CURSOR_STREAM_ARROW 1        // the arrows' streams (1 the main target's, 2 the sub-target's); a window's is its address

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

// A picture's file in the cursors folder: <name>[.<sheet+1>][@<factor>].png, sheet 0 and factor 4 (the largest)
// without their suffix
inline void CursorFile(char* out,size_t size,const char* name,int sheet,int factor) {
    char sheetPart[4]="",sizePart[4]="";
    if (sheet>0) snprintf(sheetPart,sizeof(sheetPart),".%d",sheet+1);
    if (factor>0 && factor<int(CURSOR_FACTOR)) snprintf(sizePart,sizeof(sizePart),"@%d",factor);
    snprintf(out,size,"%s%s%s.png",name,sheetPart,sizePart);
}
// The plain art's name for a coloured one: the style before its first -; false where name has no palette
inline bool CursorPlainName(const char* name,char* out,size_t size) {
    const char* dash=name ? strchr(name,'-') : nullptr;
    if (!dash || dash==name || size_t(dash-name)>=size) return false;
    memcpy(out,name,size_t(dash-name)); out[dash-name]=0;
    return true;
}
// How many sheets a name has: those there one after another from the first (exists(sheet), 0 to CURSOR_SHEETS-1)
template<class Exists> inline unsigned CursorSheetCount(Exists exists) {
    unsigned n=0;
    while (n<CURSOR_SHEETS && exists(int(n))) n++;
    return n;
}

// The sheets loaded, in the cursor look's textures: the name's art first (art of them), then its style's plain art
// (plain of them, none where the name has no palette or it is not there). Every one has the game's cursor's hash,
// so the look finds the first; the swap draws with the one picked here.
struct CursorSheets { unsigned art=0, plain=0; };
// The texture to draw a cursor's draw with: the plain art for the sub-target's arrow (sub) where it is there, else the
// name's; its sheet the loop's count of times round, of as many sheets as that art has
inline int32_t CursorPick(const CursorSheets& s,bool sub,uint32_t loop) {
    if (!s.art) return 0;
    if (sub && s.plain) return int32_t(s.art+loop%s.plain);
    return int32_t(loop%s.art);
}
// Whether a draw is the sub-target's arrow, by its vertices' colour (rgb, as the game sent it): anything but 808080,
// the main target's and the menus'; a draw whose colour is not known (SKIN_ANY) is not
inline bool CursorSub(uint32_t rgb) { return rgb!=SKIN_ANY && rgb!=CURSOR_TARGET; }
// A screen-space draw's first vertex's colour (RGB), SKIN_ANY where it has none or its vertices are not to hand
inline uint32_t CursorDrawColour(const void* data,unsigned count,unsigned stride,uint32_t fvf) {
    if (!data || !count || !(fvf & D3DFVF_DIFFUSE) || (fvf & D3DFVF_POSITION_MASK)!=D3DFVF_XYZRHW || stride<20) return SKIN_ANY;
    uint32_t c; memcpy(&c,static_cast<const uint8_t*>(data)+16,4);
    return c&0xffffff;
}
// Which of the game's six cells a draw is of (0 to 5, in the order played), from its texture places: the middle of
// the box they span, in the game's 64x64 atlas, whichever way the cell is turned on the screen (its corners give the
// turn, the box is the cell's either way), and whatever size the picture drawn is (its places are shares of it).
// The cells: two columns (u 0 and 32) of three (v 1, 22 and 43), each 32 by 20 texels. -1 where the places are not
// to hand or span more than a cell.
inline int CursorCell(const void* data,unsigned count,unsigned stride,uint32_t fvf) {
    if (!data || count<3 || (fvf & D3DFVF_POSITION_MASK)!=D3DFVF_XYZRHW) return -1;
    unsigned at=16; if (fvf & D3DFVF_DIFFUSE) at+=4; if (fvf & D3DFVF_SPECULAR) at+=4;
    if (((fvf & D3DFVF_TEXCOUNT_MASK)>>D3DFVF_TEXCOUNT_SHIFT)<1 || stride<at+8) return -1;
    const auto* bytes=static_cast<const uint8_t*>(data);
    float lo[2]={1e9f,1e9f},hi[2]={-1e9f,-1e9f};
    for (unsigned i=0;i<count;i++) {
        float t[2]; memcpy(t,bytes+size_t(i)*stride+at,8);
        for (int j=0;j<2;j++) { if (t[j]<lo[j]) lo[j]=t[j]; if (t[j]>hi[j]) hi[j]=t[j]; }
    }
    const float u=(lo[0]+hi[0])*32,v=(lo[1]+hi[1])*32,du=(hi[0]-lo[0])*64,dv=(hi[1]-lo[1])*64;
    if (!(du<=36 && dv<=24) || !(u>=0 && u<64 && v>=0 && v<64)) return -1;
    return (u<32 ? 0 : 3)+(v<21.5f ? 0 : v<42.5f ? 1 : 2);
}
// The times round the loop a clock says (ms, milliseconds) for a cursor showing cell, at the game's CURSOR_RATE: the
// whole loops nearest the cells drawn since less the cell, counted round twelve loops (each of 1 to 4 sheets a
// whole number of times round in it, so it holds across the clock's own wrap)
inline uint32_t CursorClockLoop(uint32_t ms,int cell) {
    const double period=CURSOR_CELLS*12.0;
    const double cells=fmod(double(ms)*CURSOR_RATE/1000.0,period);
    long loop=long(floor((cells-(cell<0 ? 0 : cell))/CURSOR_CELLS+0.5));
    loop=((loop%12)+12)%12;
    return uint32_t(loop);
}
// Each cursor on the screen followed apart, as a stream of draws the plugin can tell from the others (the arrow it
// was asked for, the game window it is drawn in), so each holds whatever its own pace and phase: a stream's loop
// counts the times its cells have started again (a cell before the last one it drew). Its first draw in a frame
// decides; a second in the same frame (another cursor in that window) takes its sheet. One not drawn for CURSOR_IDLE
// frames goes on from where its cells are next, its count kept. A draw known to no stream (key 0) has the clock's.
// A stream first seen starts from the clock's count, so cursors that share the game's phase start on one sheet.
struct CursorPhase {
    struct Stream { uintptr_t key=0; uint32_t frame=0; int cell=-1; uint32_t loop=0; bool used=false; };
    Stream streams[CURSOR_STREAMS];
    uint32_t Loop(uintptr_t key,uint32_t frame,int cell,uint32_t ms) {
        if (!key || cell<0) return CursorClockLoop(ms,cell);   // no stream, or no cell to follow: the clock's
        Stream* s=nullptr;
        for (auto& x:streams) if (x.used && x.key==key) { s=&x; break; }
        if (!s) {   // a stream unused, or the one longest undrawn
            s=&streams[0];
            for (auto& x:streams) {
                if (!x.used) { s=&x; break; }
                if (frame-x.frame>frame-s->frame) s=&x;
            }
            s->used=true; s->key=key; s->frame=frame; s->cell=cell; s->loop=CursorClockLoop(ms,cell);
            return s->loop;
        }
        if (frame==s->frame) return s->loop;
        if (cell>=0 && s->cell>=0 && cell<s->cell && frame-s->frame<=CURSOR_IDLE) s->loop++;
        if (cell>=0) s->cell=cell;
        s->frame=frame;
        return s->loop;
    }
    void Clear() { for (auto& x:streams) x=Stream(); }
};
