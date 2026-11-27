/*
This file is part of Nameplate.
Copyright (C) 2024 BunnyBox Productions

Nameplate is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as
published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.

Nameplate is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty
of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.

You should have received a copy of the GNU General Public License along with Nameplate.
If not, see <https://www.gnu.org/licenses/>.
*/

#pragma once

#include <stdint.h>

#define UNICODE_MAX_PATH 32768

#include "Version.h"

// Optional sidecar: ABI-3 clients that do not need these features remain valid.
struct HookCapabilities {
    char Magic[16];
    uint32_t Size, Version, Features, Build;
};
enum : uint32_t { FEATURE_EDGE_RADIUS = 1, FEATURE_SOFT_RECT = 2, FEATURE_TIGHT_EDGE = 4, FEATURE_DOUBLED = 8, FEATURE_SOFT_TEXTURE = 16,
    FEATURE_TEXTURES_32 = 32, // 1.43: HookDraw's and HookPopupDraw's TexturesExtra, quads' Texture 8 to 31
    FEATURE_FONT_EACH_FRAME = 64, // 1.52: HookShared's FontTexture is imgui's font texture as of every frame presented, not only one a name was drawn in
    FEATURE_LAYER_STRIPS = 128, // 1.57: HookLayers' Strips, a layer's world-space triangle strip (HookLayerStrips)
    FEATURE_LAYER_TOWARD = 256 }; // 1.58: a layer drawing's LAYER_TOWARD distance, its point brought toward the eye

// What a name is over. Every name is in exactly one category, and a category's names are shown or
// hidden together.
enum : uint32_t {
    CATEGORY_SELF     = 1 << 0, // the local player
    CATEGORY_PARTY    = 1 << 1, // the others of the local player's party, trusts among them
    CATEGORY_ALLIANCE = 1 << 2, // the other parties of the alliance
    CATEGORY_PLAYER   = 1 << 3, // every other player
    CATEGORY_MY_PET   = 1 << 4, // the local player's pet
    CATEGORY_PET      = 1 << 5, // anyone else's pet, trust or fellow
    CATEGORY_NPC      = 1 << 6, // what cannot be fought
    CATEGORY_MONSTER  = 1 << 7, // what can, charmed players among them

    CATEGORY_COUNT    = 8,
    CATEGORY_ALL      = (1 << CATEGORY_COUNT) - 1,
};

enum : uint32_t {
    OPTION_ALWAYS_TARGET = 1 << 0, // the target's name is shown whatever its category, unless it is the local player's own

    OPTION_ALL           = OPTION_ALWAYS_TARGET,
};

// What is known of one name, in HookName::Flags
enum : uint32_t {
    NAME_WANTED      = 1 << 0, // not hidden by its category, or shown in spite of it
    NAME_DRAWN       = 1 << 1, // drawn by the client: wanted, and not claimed by an addon
    NAME_STARS       = 1 << 2, // the client was about to draw the Job Mastery stars over it
    NAME_TARGET      = 1 << 3, // it is the local player's target
    NAME_CHARMED     = 1 << 4, // a player who can be fought
    NAME_WHITELISTED = 1 << 5, // a player on the whitelist
    NAME_ON_SCREEN   = 1 << 6, // in front of the camera: ScreenX, ScreenY and Depth are filled in
    NAME_OVERRIDDEN  = 1 << 7, // shown or hidden by HookShared::Override, and not by its category
    NAME_CUSTOM      = 1 << 8, // drawn by the plugin, from what an addon left for it in HookDraw
};

enum : uint8_t {
    OVERRIDE_NONE = 0, // by category
    OVERRIDE_SHOW = 1,
    OVERRIDE_HIDE = 2,
};

#define HOOK_VERSION 3
#define HOOK_NAMES_MAX 256
#define HOOK_ENTITIES 0x900     // the client's entities, by index
#define HOOK_CLAIM_TIME 500000  // microseconds a claim lasts without being made again: half a second, at any frame rate
#define HOOK_NAME_SIZE 28
#define HOOK_TEXT_SIZE 48
#define HOOK_QUADS_MAX 16384    // the quads of every name an addon has drawn, together
#define HOOK_QUADS_PER_NAME 256 // and of one
#define HOOK_TEXTURES 8
#define HOOK_TEXTURES_EXTRA 24 // 1.43: after the 1.0 layout, in HookDraw and HookPopupDraw (FEATURE_TEXTURES_32)
#define HOOK_TEXTURES_ALL (HOOK_TEXTURES + HOOK_TEXTURES_EXTRA)
// A texture's address an addon cannot give: imgui's font texture, which the plugin reads for itself
// as it draws. Its id is 64 bits, and a Lua integer in this client 32: once the texture is above
// 2 GB, as it can be after a while on Windows, Ashita cannot hand it to Lua at all.
#define HOOK_TEXTURE_FONT 1
// How long what an addon has drawn is good for. Eight frames, not two: under TrueFPS the game can
// present a few frames before the addons are next run, and two let the client's names through for one.
#define HOOK_DRAW_FRAMES 8

// One name the client was about to draw last frame.
struct HookName {
    uint32_t EntityIndex;
    uint32_t ServerId;
    uint32_t Category;  // one of CATEGORY_*
    uint32_t Flags;     // NAME_*
    float X, Y, Z;      // where the client puts the name, in the world: the point above the head
    float Scale;        // 1 near to, falling to 0 as the name nears the distance it is no longer drawn at
    float ScreenX;      // the same point on screen, in pixels from the top left
    float ScreenY;
    float Depth;        // how far in front of the camera it is
    uint32_t NameColor; // the client's colour for the name, as 0xAARRGGBB with 0x80 for full
    uint32_t IconColor; // its colour for the linkshell pearl, as 0xAABBGGRR with 0x80 for full
    char Name[HOOK_NAME_SIZE]; // the entity's name

    // The name as the client writes it: its icons first, each a single byte of 0x8E or more in the
    // client's font, then a space if there were any, then the name. Cut short if it does not fit.
    char Text[HOOK_TEXT_SIZE];
};

// What an addon reads and writes: found in this DLL by its first 16 bytes. See README.md.
struct HookShared {
    char Magic[16];
    uint32_t Version;    // HOOK_VERSION
    uint32_t Size;       // of this, and of one name: an addon that has them otherwise does not read on
    uint32_t NameSize;
    uint32_t Hooked;     // 1 while the client's two calls that draw a name are in this plugin's hands

    // Written by addons, and by the plugin's commands
    uint32_t Hidden;     // the categories whose names are hidden
    uint32_t Options;    // OPTION_*
    uint32_t Claimed;    // the categories an addon draws itself: wanted, listed, and not drawn by the client
    uint32_t ClaimFrame; // the Frame the claim was last made in; it lapses HOOK_CLAIM_TIME after the plugin sees it

    // Written by the plugin
    uint32_t Frame;      // counts the frames drawn
    uint32_t Count;      // the names of the last frame
    float Width;         // the size of the picture ScreenX and ScreenY are places in: the client's window
    float Height;
    uint32_t Sequence;   // goes up each time the names are made ready, which is more than once a frame
    uint32_t Draw;       // where the HookDraw is, for an addon that has the plugin draw names for it
    float TargetWidth;   // the size of the picture the client draws the world on, which may be larger
    float TargetHeight;  // than its window: 0 until a name has been drawn
    uint32_t FontTexture; // imgui's font texture, for an addon that reads its letters back: as the frame was last presented (1.52,
                          // FEATURE_FONT_EACH_FRAME; before, as the plugin last drew HOOK_TEXTURE_FONT from), 0 while it has none ready

    uint8_t Override[HOOK_ENTITIES]; // OVERRIDE_* for each entity, by index; written by addons
    HookName Names[HOOK_NAMES_MAX];

    // After the 1.0 layout (plugins/ABI.md), from 1.42: read only where Size reaches them
    uint32_t LoadId;          // a number of its own each time the plugin is loaded, never 0: another is another plugin
    uint32_t NamesDropped;    // names the client drew last frame that Names had no room for
    uint32_t DrawingsRefused; // addons' drawings refused since loading: more quads than a name may have, or past QuadCount
};

enum : uint32_t {
    QUAD_EDGED = 1 << 0,
    QUAD_EDGE_OPACITY = 1 << 1, // Reserved's low byte holds edge opacity, 0 to 255
    QUAD_SOFT_RECT = 1 << 2, // unedged rectangle: one-pixel screen-space alpha fringe (1.32; textured as well 1.37)
    QUAD_EDGE_RADIUS = 1 << 4, // Reserved bits 8..23: explicit radius in 1/256 target pixels (1.34)
    QUAD_TIGHT_EDGE = 1 << 3, // edged icon: cap halo at one target pixel and omit downward shadow (1.33)
    QUAD_DOUBLED = 1 << 5, // its colour doubled as the client's own are: 0x80 is the texture as it is, more brightens
                           // it (MODULATE2X), as the client draws a linkshell pearl; its edge never doubled (1.36)
};

// One rectangle of a name an addon has drawn: a letter, or an icon.
struct HookQuad {
    float X0, Y0, X1, Y1; // its corners, in pixels of the client's picture, from where the client puts the name
    float U0, V0, U1, V1; // and the same corners in its texture
    uint32_t Color;       // as 0xAARRGGBB
    uint32_t Texture;     // which of HookDraw::Textures
    uint32_t Flags;       // QUAD_*; explicit edge opacity requires both bits
    uint32_t Reserved;    // low byte: edge opacity; bits 8..23: radius * 256 when QUAD_EDGE_RADIUS is set

    float EdgeRadius(float edge) const {
        if ((Flags & QUAD_EDGED) == 0 || !(EdgeOpacity() > 0)) { return 0; }
        if ((Flags & QUAD_EDGE_RADIUS) != 0) {
            const float radius = static_cast<float>((Reserved >> 8) & 0xFFFF) / 256.0f;
            return radius > 8 ? 8 : radius;
        }
        if (!(edge > 0)) { return 0; }
        edge = edge > 8 ? 8 : edge;
        return (Flags & QUAD_TIGHT_EDGE) != 0 && edge > 1 ? 1 : edge;
    }

    bool EdgeShadow() const {
        return (Flags & QUAD_EDGED) != 0 && (Flags & QUAD_TIGHT_EDGE) == 0;
    }

    float EdgeOpacity() const {
        return (Flags & QUAD_EDGE_OPACITY) != 0 ? static_cast<float>(Reserved & 0xFF) / 255.0f : 1.0f;
    }
};

// What an addon has drawn for one entity's name.
struct HookDrawing {
    uint32_t Frame;     // HookDraw::Frame as it was drawn: one from before is not this frame's
    uint32_t First;     // its quads, in HookDraw::Quads
    uint32_t Count;
    float Alpha;        // 0 to 1: how solid the whole of it is
    float Edge;         // how thick the edge is round the quads that have one, in pixels; 0 for none
    uint32_t EdgeColor; // as 0xAARRGGBB
};

// Names drawn by an addon for the plugin to put in the picture: found through HookShared::Draw.
// Every frame the addon sets Frame to HookShared::Frame, QuadCount to 0, and then for each name it
// draws adds its quads and fills in its entity's drawing. While the addon claims the name's category,
// the plugin draws those quads where the client was about to draw the name, as deep in the picture
// as the name is, so that whatever is in front of it hides it.
struct HookDraw {
    uint32_t Frame;
    uint32_t QuadCount;
    uint32_t QuadsMax;  // HOOK_QUADS_MAX
    uint32_t Reserved; // optional 16.16 horizontal outline fit; 0 means legacy 1:1
    uint32_t Textures[HOOK_TEXTURES]; // each an IDirect3DTexture8*, HOOK_TEXTURE_FONT, or 0
    HookDrawing Entities[HOOK_ENTITIES];
    HookQuad Quads[HOOK_QUADS_MAX];
    // After the 1.0 layout: a quad's Texture 8 to 31, as Textures. There only with FEATURE_TEXTURES_32: an
    // addon writes them only then, as nothing else says how large this is
    uint32_t TexturesExtra[HOOK_TEXTURES_EXTRA];

    float HorizontalFit() const {
        return Reserved != 0 ? static_cast<float>(Reserved) / 65536.0f : 1.0f;
    }
};

// Addons that draw names besides the one claiming through HookShared (1.45): found by magic. An addon takes a
// free slot (Owner 0) by writing a number of its own into Owner, then each frame claims its categories as
// HookShared's claim is made (Categories, ClaimFrame) and draws into the slot's HookDraw, at Draw, as
// HookShared::Draw is drawn into. The client draws no name whose category anyone claims. Of those claiming
// a name's category, by Priority, highest first (HookShared's own claim is HOOK_CLAIM_PRIORITY), the first
// that has drawn that name this frame draws it: a higher one can leave names to a lower. A claim not made
// again lapses as HookShared's does, and the plugin then frees the slot (Owner 0).
#define HOOK_CLAIM_SLOTS 3
#define HOOK_CLAIM_PRIORITY 100

struct HookClaimSlot {
    uint32_t Owner;      // the addon's own number, never 0; 0: free. Written by the addon taking it
    uint32_t Categories; // the categories it draws, CATEGORY_*
    uint32_t ClaimFrame; // the HookShared::Frame the claim was last made in
    uint32_t Priority;   // higher draws a name first
    uint32_t Draw;       // the plugin's: where the slot's HookDraw is
    uint32_t Reserved[3];
};

struct HookClaims {
    char Magic[16];          // "NAMEHOOKCLAIMS"
    uint32_t Version;        // 1
    uint32_t Size;
    uint32_t SlotSize;
    uint32_t SlotsMax;       // HOOK_CLAIM_SLOTS
    uint32_t SharedPriority; // HOOK_CLAIM_PRIORITY: HookShared's own claim among the slots'
    uint32_t Reserved[3];
    HookClaimSlot Slots[HOOK_CLAIM_SLOTS];
};

// Layers of the world (1.46): found by magic. An addon takes a free layer (Owner 0) as it takes a claim slot,
// and each frame renews it (ClaimFrame) and fills its HookLayerDraw, at Draw: drawings anchored to an entity
// (at its name's point, offset in the world) or to a point of the world, each drawn as a name is: as deep in
// the picture as its point, hidden by what is in front of it unless asked otherwise, and under lens's warp
// at its own shape. Layers are drawn by Order, lowest first. One not renewed lapses as a claim does, and the
// plugin frees it. A point of the world is drawn as the client draws its first name of a frame, and an
// entity's as the client comes to its name: none while the game's names are switched off.
#define HOOK_LAYERS 4
#define HOOK_LAYER_DRAWINGS 512
#define HOOK_LAYER_QUADS 8192

enum : uint32_t {
    LAYER_AT_ENTITY = 1 << 0, // at EntityIndex's name point, X, Y and Z added: drawn while ServerId is still its
                              // (1.59: for two seconds after its name was last drawn, at the point it had, moved with the entity)
    LAYER_AT_WORLD  = 1 << 1, // at X, Y and Z
    LAYER_DRAW_OVER = 1 << 2, // over everything, never hidden by what is in front of it
    // 1.58 (FEATURE_LAYER_TOWARD): bits 8 to 15 a distance in tenths of a yalm (0 none, to 25.5): the drawing's point
    // (the entity's name point with X, Y and Z added, or the point of the world) brought that far toward the eye of
    // the camera it is placed with this frame, along the line of sight (so it stays where it is in the picture, only
    // nearer in depth), by no more than half the way to the eye. A plugin before 1.58 ignores these bits.
    LAYER_TOWARD_SHIFT = 8,
    LAYER_TOWARD_MASK = 0xFFu << LAYER_TOWARD_SHIFT,
};
#define LAYER_TOWARD_UNIT 0.1f   // yalms in a step of LAYER_TOWARD
#define LAYER_TOWARD_OF_WAY 0.5f // the most of the way to the eye a point is brought

struct HookLayerDrawing {
    uint32_t Flags;       // LAYER_*: one of LAYER_AT_ENTITY and LAYER_AT_WORLD; LAYER_TOWARD's bits (1.58)
    uint32_t EntityIndex; // with LAYER_AT_ENTITY
    uint32_t ServerId;    // and who that must be: an index another has since is not drawn at
    float X, Y, Z;        // the point of the world, or the offset from the entity's name point
    HookDrawing Drawing;  // as a name's: its Frame is HookLayerDraw::Frame, its quads in HookLayerDraw::Quads
};

struct HookLayerDraw {
    uint32_t Frame;       // HookShared::Frame it was drawn for
    uint32_t QuadCount;
    uint32_t QuadsMax;    // HOOK_LAYER_QUADS
    uint32_t Reserved;    // optional 16.16 horizontal outline fit, as HookDraw's; 0 means 1:1
    uint32_t Textures[HOOK_TEXTURES_ALL]; // each an IDirect3DTexture8*, HOOK_TEXTURE_FONT, or 0
    uint32_t Count;       // drawings
    uint32_t DrawingsMax; // HOOK_LAYER_DRAWINGS
    HookLayerDrawing Drawings[HOOK_LAYER_DRAWINGS];
    HookQuad Quads[HOOK_LAYER_QUADS];

    float HorizontalFit() const {
        return Reserved != 0 ? static_cast<float>(Reserved) / 65536.0f : 1.0f;
    }
};

struct HookLayerSlot {
    uint32_t Owner;      // the addon's own number, never 0; 0: free
    uint32_t ClaimFrame; // the HookShared::Frame it was last renewed in
    uint32_t Order;      // drawn lowest first
    uint32_t Draw;       // the plugin's: where the layer's HookLayerDraw is
    uint32_t Reserved[4];
};

// A layer's triangle strip in the world (1.57, FEATURE_LAYER_STRIPS): found through HookLayers::Strips, by the
// layer's slot. Each frame the addon fills Vertices, then sets Count and Frame (HookShared::Frame). The plugin
// draws them as one D3DPT_TRIANGLESTRIP (strips joined by repeated vertices), points of the world put through
// the camera names are placed with (world identity, HookCamera's view and projection, so Direct3D clips what
// is behind the camera), as the layer's drawings at points of the world are drawn, after them; its colour the
// texture's times the vertex's, or with STRIPS_ADD_SMOOTH the vertex's going toward white where the texture is
// light (D3DTOP_ADDSMOOTH), alpha the two multiplied; blended, never written to the picture's depth, tested
// against it (less or equal) only with STRIPS_DEPTH_TEST. A strip drawn lately (HOOK_DRAW_FRAMES) is drawn under
// each frame's camera; it lapses with its layer. One of more than VerticesMax vertices, or a Texture past the
// layer's 32, is refused and counted in HookShared::DrawingsRefused.
#define HOOK_STRIP_VERTICES 8192

enum : uint32_t {
    STRIPS_DEPTH_TEST = 1 << 0, // hidden by what is in front of it
    STRIPS_ADD_SMOOTH = 1 << 1, // D3DTOP_ADDSMOOTH on stage 0, not D3DTOP_MODULATE
};

struct HookStripVertex {
    float X, Y, Z;  // a point of the world
    uint32_t Color; // as 0xAARRGGBB
    float U, V;     // in the texture
};

struct HookLayerStrips {
    uint32_t Frame;       // HookShared::Frame it was drawn for
    uint32_t Count;       // vertices, 3 or more to draw
    uint32_t VerticesMax; // HOOK_STRIP_VERTICES
    uint32_t Flags;       // STRIPS_*
    uint32_t Texture;     // which of the layer's HookLayerDraw::Textures, 0 to 31
    uint32_t Reserved[3];
    HookStripVertex Vertices[HOOK_STRIP_VERTICES];
};

struct HookLayers {
    char Magic[16];    // "NAMEHOOKLAYERS"
    uint32_t Version;  // 1
    uint32_t Size;
    uint32_t SlotSize;
    uint32_t SlotsMax; // HOOK_LAYERS
    uint32_t Reserved[4];
    HookLayerSlot Slots[HOOK_LAYERS];
    // After the 1.0 layout, from 1.57: where each slot's HookLayerStrips is, by the slot's index (0 before)
    uint32_t Strips[HOOK_LAYERS];
};

// Independent additive world-space layer. Found by magic without changing HookShared.
// Version 2: a texture may be HOOK_TEXTURE_FONT, which version 1 would have taken for an address.
// A bubble never claims a name or obeys its category's hide setting. ServerIds prevents
// stale speech attaching to a new entity which reused an index.
struct HookBubbles {
    char Magic[16];
    uint32_t Version;
    uint32_t Size;
    uint32_t DrawSize;
    uint32_t ServerIds[HOOK_ENTITIES];
    HookDraw Draw;
};

// The damage numbers (and "Miss!") the client pops up over whoever was hit: found by magic, like the
// bubbles, without changing HookShared. The list is of those the client drew, or would have drawn, last
// frame: one off screen is not drawn, and is not listed.
#define HOOK_POPUPS_MAX 64
#define HOOK_POPUP_TEXT_SIZE 20 // the client draws 16 characters at most

enum : uint32_t {
    POPUP_DRAWN     = 1 << 0, // drawn by the client: not claimed
    POPUP_ON_SCREEN = 1 << 1, // ScreenX, ScreenY and Depth are filled in
    POPUP_TARGET    = 1 << 2, // EntityIndex is who was hit
    POPUP_SOURCE    = 1 << 3, // SourceIndex is who hit them
};

struct HookPopup {
    uint32_t Id;          // the same for as long as the popup is drawn, a new one for each; never 0
    uint32_t Object;      // the client's object that draws it
    uint32_t EntityIndex; // who it is over, who was hit: with POPUP_TARGET
    uint32_t SourceIndex; // who hit them: with POPUP_SOURCE
    uint32_t Flags;       // POPUP_*
    uint32_t Color;       // as the client draws it, 0xAARRGGBB with 0x80 for full: the alpha is its fading
    uint32_t FirstFrame;  // the HookShared::Frame it was first listed in
    float X, Y, Z;        // where the client puts it in the world
    float Scale;          // the client's size for it, before the damage font size
    float Width, Height;  // and after: what the client draws a letter at
    float ScreenX, ScreenY, Depth; // the same point on screen, as for a name
    char Text[HOOK_POPUP_TEXT_SIZE];
};

struct HookPopups {
    char Magic[16];       // "NAMEHOOKPOPUPS"
    uint32_t Version;     // 1
    uint32_t Size;
    uint32_t PopupSize;
    uint32_t Hooked;      // 1 while the client's popups go through the plugin
    uint32_t Claimed;     // written by an addon: not 0, the client draws no popups, the addon does
    uint32_t ClaimFrame;  // HookShared::Frame the claim was last made in; it lapses as a name claim does
    uint32_t Frame;       // HookShared::Frame of the list
    uint32_t Count;
    uint32_t Sequence;    // goes up each time the list is made ready
    uint32_t Draw;        // where the HookPopupDraw is, for an addon that has the plugin draw claimed popups
    HookPopup Popups[HOOK_POPUPS_MAX];
};

#define HOOK_POPUP_QUADS_MAX 4096 // the quads of every popup an addon has drawn, together

enum : uint32_t {
    POPUP_DRAW_OVER = 1 << 0, // drawn over everything, never hidden by what is in front of it
};

// What an addon has drawn for one popup: its quads are placed as a name's are, from the popup's point.
struct HookPopupDrawing {
    uint32_t Id;          // the popup's HookPopup::Id
    uint32_t Flags;       // POPUP_DRAW_*
    HookDrawing Drawing;  // as for a name; its Frame is HookPopupDraw::Frame
};

// Claimed popups drawn by an addon for the plugin to put in the picture: found through HookPopups::Draw.
// Every frame the addon sets Frame to HookShared::Frame, Count and QuadCount to 0, and then for each
// popup it draws adds its quads and a drawing. While the popups are claimed, the plugin draws a
// popup's quads where and when the client was about to draw the popup, so they rise and go with it.
struct HookPopupDraw {
    uint32_t Frame;
    uint32_t QuadCount;
    uint32_t QuadsMax;    // HOOK_POPUP_QUADS_MAX
    uint32_t Reserved;    // optional 16.16 horizontal outline fit, as HookDraw's; 0 means 1:1
    uint32_t Textures[HOOK_TEXTURES]; // each an IDirect3DTexture8*, HOOK_TEXTURE_FONT, or 0
    uint32_t Count;       // drawings
    uint32_t DrawingsMax; // HOOK_POPUPS_MAX
    HookPopupDrawing Drawings[HOOK_POPUPS_MAX];
    HookQuad Quads[HOOK_POPUP_QUADS_MAX];
    uint32_t TexturesExtra[HOOK_TEXTURES_EXTRA]; // as HookDraw's (FEATURE_TEXTURES_32)

    float HorizontalFit() const {
        return Reserved != 0 ? static_cast<float>(Reserved) / 65536.0f : 1.0f;
    }
};

// The camera names are placed with, as the plugin readied it for this frame's names (1.44): found by magic,
// for an addon to place anything over the world as names are placed. Readied as the client draws its first
// name of a frame, so a frame without names leaves it as it was: Frame says which frame it is.
struct HookCamera {
    char Magic[16];         // "NAMEHOOKCAMERA"
    uint32_t Version;       // 1
    uint32_t Size;
    uint32_t Frame;         // the HookShared::Frame it was readied in
    uint32_t Valid;         // 1 once readied; 0 before, or when the device would not say
    float View[16];         // as Direct3D has them, row by row
    float Projection[16];
    float ViewProjection[16]; // the two together: a point (x, y, z, 1) times this is in the picture
    float ViewportX, ViewportY, ViewportWidth, ViewportHeight, ViewportMinZ, ViewportMaxZ; // the picture's
    uint32_t Lens;          // 1 while lens warps the world: the point then shows where lens::ScreenOf puts it
    uint32_t LensMode;      // lens::Mode
    float LensStrength, LensTanH, LensTanV;
};

// What the plugin asks of its host once a frame, for sorting names into categories. An id or index of
// 0 is none.
struct FrameFacts {
    uint32_t PartyIds[6];      // server ids: the local player's party
    uint32_t AllianceIds[12];  // and the other two parties of the alliance
    uint32_t TargetIndex;      // the local player's target
    uint32_t PetIndex;         // and pet
    uint8_t Pets[HOOK_ENTITIES / 8]; // a bit for each entity that is somebody's pet, trust or fellow
};

#define FACTS_PETS_EVERY 16     // frames between one look for everybody's pets and the next

enum class MESSAGE : uint32_t {
    PLUGIN_LOAD_ERROR,
    PLUGIN_UNLOAD_ERROR,

    SHORT_HELP,
    LONG_HELP,
    LOAD_ERROR,
    SAVE_ERROR,
    PATCH_ERROR, // a live change to the client's code left undone: the code is not as this plugin left it

    MESSAGE_MAX,
};

// The settings file, defaults.ini: the sizes and the stars (kept where the client's patched code reads
// them), the hidden categories and the target option (kept in HookShared, where addons change them),
// and whether every call that draws a name is taken
class NameplateSettings {
    friend class Nameplate;
    public:
        int Init();
        int Load(const wchar_t* basePath);
        int Save(const wchar_t* basePath);

    private:
        void Normalize();
};

class Nameplate {
    public:
        virtual void Debug(const char* text) = 0;

        virtual void ShowMessage(MESSAGE message, int param = 0) = 0;
        // A command that was not understood: command is its first word after the plugin's name
        virtual void CommandError(const char* command) = 0;
        virtual bool GetConfigPath(wchar_t path[UNICODE_MAX_PATH]) = 0;

        // The party, the target and the local player's pet, asked for once a frame. Pets, which is
        // found by going through every player there is, is asked for with them only now and then:
        // withPets says when, and it is otherwise to be left as it is.
        virtual void GetFrameFacts([[maybe_unused]] FrameFacts& facts, [[maybe_unused]] bool withPets) {}

        // An entity's spawn flags (0x10 for what can be fought). Called from the client's name drawing
        // code, once per name that is not a player's.
        virtual uint32_t GetSpawnFlags([[maybe_unused]] uint32_t entityIndex) {
            return 0;
        }

        // Called from the client's name drawing code before the first name of each frame. fresh is
        // whether an addon has drawn names for this frame. Gives back the size of the picture the
        // client is drawing on.
        virtual void BeginNames([[maybe_unused]] const HookDraw& draw, [[maybe_unused]] bool fresh, [[maybe_unused]] float& targetWidth, [[maybe_unused]] float& targetHeight) {}

        // Puts an addon's drawing of a name in the picture, at this point of the world (three floats).
        // Called from the client's name drawing code, in place of the client drawing the name. owner is
        // whose drawing it is: 0 for HookShared's claim, 1 to HOOK_CLAIM_SLOTS for a slot's (HookClaims).
        virtual void DrawCustom([[maybe_unused]] uint32_t owner, [[maybe_unused]] uint32_t entityIndex, [[maybe_unused]] const HookDrawing& drawing, [[maybe_unused]] const HookQuad* quads, [[maybe_unused]] const float* position) {}

        // Before the first name of each frame, for each claim slot (0 to HOOK_CLAIM_SLOTS - 1, every frame, in
        // order): its HookDraw, and whether it claims anything and has drawn lately enough to be drawn from
        virtual void BeginSlot([[maybe_unused]] uint32_t slot, [[maybe_unused]] const HookDraw& draw, [[maybe_unused]] bool fresh) {}

        // Before the first name of each frame, for each layer (0 to HOOK_LAYERS - 1, every frame, in order):
        // its drawing, and whether it is taken and drawn lately enough to be drawn from. Then, as each is
        // drawn, one of its drawings at this point of the world (three floats); slot is where it is in
        // HookLayerDraw::Drawings, over whether to draw it over everything.
        virtual void BeginLayer([[maybe_unused]] uint32_t layer, [[maybe_unused]] const HookLayerDraw& draw, [[maybe_unused]] bool fresh) {}
        virtual void DrawLayer([[maybe_unused]] uint32_t layer, [[maybe_unused]] uint32_t slot, [[maybe_unused]] const HookDrawing& drawing,
            [[maybe_unused]] const HookQuad* quads, [[maybe_unused]] const float* position, [[maybe_unused]] bool over) {}
        // A layer's triangle strip in the world (HookLayerStrips), count vertices of it, checked: drawn after the
        // layer's drawings at points of the world, as a frame's names begin
        virtual void DrawLayerStrips([[maybe_unused]] uint32_t layer, [[maybe_unused]] const HookLayerStrips& strips, [[maybe_unused]] uint32_t count) {}

        virtual void BeginBubbles([[maybe_unused]] const HookDraw& draw, [[maybe_unused]] bool fresh) {}

        // Called from the client's popup drawing before the first claimed popup of a frame: fresh is
        // whether an addon has drawn popups lately enough. Then, in place of the client drawing a
        // claimed popup, its drawing at this point of the world (three floats); slot is where the
        // drawing is in HookPopupDraw::Drawings.
        virtual void BeginPopups([[maybe_unused]] const HookPopupDraw& draw, [[maybe_unused]] bool fresh) {}
        virtual void DrawPopup([[maybe_unused]] uint32_t slot, [[maybe_unused]] const HookPopupDrawing& drawing,
            [[maybe_unused]] const HookQuad* quads, [[maybe_unused]] const float* position) {}
        virtual void DrawBubble([[maybe_unused]] uint32_t entityIndex, [[maybe_unused]] const HookDrawing& drawing,
            [[maybe_unused]] const HookQuad* quads, [[maybe_unused]] const float* position) {}

        // The entity whose actor this is (the client's object for it, never 0), or HOOK_ENTITIES for
        // none. Asked once for each new damage popup, of who was hit and who hit them.
        virtual uint32_t GetActorEntity([[maybe_unused]] uintptr_t actor) {
            return HOOK_ENTITIES;
        }

        // A look at what the client is drawing on at the moment it draws a name, said in the chat log.
        // Asked for by the probe command, and called from the client's name drawing code, once.
        virtual void ProbeScene() {}

        // The same, as the client draws a claimed damage popup, with where its point (three floats) comes
        // in the picture and whether an addon has drawn it (found). Asked for by /namehook popups probe.
        virtual void ProbePopup([[maybe_unused]] const float* position, [[maybe_unused]] bool found) {}

        // The client has drawn a line of a name itself, with its own functions, since the host last
        // drew for an addon: whatever the host kept of the device's state is no longer the client's
        virtual void ClientDrew() {}

        // Says in the chat log what drawing for addons has cost of late, for /namehook perf: the host's own
        virtual void SayPerformance() {}

        // Whether the host may keep the device's state it captured for one addon-drawn name, and put it
        // back after the next, while the client has drawn nothing between: /namehook keepstates
        bool KeepsStates() const;

        int Init();
        int Deinit();

        int LoadSettings();
        int SaveSettings();
        int Update();

        bool ParseCommand(const char* cmd, bool includesName);

        // Makes the names drawn so far this frame the ones addons read, each with its place on screen
        // worked out from the camera's view and projection (16 floats each, as Direct3D has them; null
        // for none). With frameDone the frame is over, and the next begins with no names.
        void Publish(const float* view, const float* projection, bool frameDone);

        // Whether Publish has names to make ready, and so a use for the view and the projection: the
        // client ends a scene many times a frame, and the names are drawn in one of them
        bool WantsPublish(bool frameDone) const;

        // imgui's font texture as the host finds it as a frame is presented, for HookShared's FontTexture:
        // 0 while imgui has none ready. Told every frame, drawn names or not.
        void NoteFontTexture(uint32_t texture);

        // The camera the host has readied for this frame's names, for addons (HookCamera): view, projection
        // and the two together (16 floats each), the viewport (x, y, width, height, min z, max z), and lens's
        // warp when it warps (null otherwise: mode, strength, tanH, tanV). Null view for none to be had.
        void PublishCamera(const float* view, const float* projection, const float* viewProjection, const float* viewport,
            const float* lens, uint32_t lensMode);
        // The player's entity index and how far (yalms, up) lens has lifted the camera with its model off the
        // ground (/jump), for this frame's names: the player's name is raised by it. 0 for none.
        void SetPlayerLift(uint32_t entityIndex, float lift);

    private:
        int LoadWhitelist();
        int SaveWhitelist();
        void ParseWhitelistCommand(const char* cmd);
        void ParseCategoryCommand(const char* cmd, int show);
        void ParsePopupsCommand(const char* cmd);
        void SayStatus();
        void SayPopups();

        NameplateSettings Settings;
};
