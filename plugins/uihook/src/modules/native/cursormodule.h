// /uihook cursor as it draws (cursor.h): a style's picture read with the skin's reader and made the cursor look's one
// texture, which the skin's swap draws in place of the game's cursor; its colours given to that picture as the skin's
// colour rules; and whether the two arrows over the world are drawn, which the party module asks (PartyHook::Arrow).
// One of the party module's parts.
#pragma once
#include <string>
#include "../../drawcontext.h"
#include "cursor.h"
#include "skinmodule.h"

class CursorModule {
public:
    SkinModule* skin=nullptr;
    DrawContext* ctx=nullptr;
    CursorTint tint;
    bool arrowsHidden=false;
    int percent=100;      // /uihook cursor scale: the arrows over the world, of the game's size
    void Init(DrawContext* context,SkinModule* skins) { ctx=context; skin=skins; }
    bool Loaded() const { return skin && skin->cursor.On(); }
    // uihook unloaded: the picture let go (the skin's Unload does it too), the arrows drawn again
    void Unload() { if (skin) skin->ReleaseCursor(); tint=CursorTint(); arrowsHidden=false; percent=100; }
    // The tint given to the picture loaded, as its colour rules
    void Tint() {
        if (Loaded()) skin->cursor.textures.front().colours=CursorColours(tint);
    }
    // <install>\addons\libs\winxi\assets\cursors\<style>.png made the cursor's picture, the one before let go where it
    // is read; false and why where it cannot be
    bool Load(const char* style,std::string& why) {
        auto* device=ctx->Device();
        if (!device) { why="no device yet"; return false; }
        const std::string path=std::string(ctx->core->GetInstallPath())+"\\addons\\libs\\winxi\\assets\\cursors\\"+style+".png";
        uint32_t width=0,height=0;
        IDirect3DTexture8* texture=SkinModule::ReadTexture(device,path.c_str(),width,height);
        if (!texture) { why=path+" could not be read"; return false; }
        skin->ReleaseCursor();
        SkinSize size; size.factor=CURSOR_FACTOR; size.width=width; size.height=height; size.texture=texture;
        SkinTexture t; t.hash=CURSOR_HASH; SkinLook::AddSize(t,size);
        // the same picture at 1 to 3 times the game's (<style>@1.png ...), where they are there: the one nearest the
        // size it is drawn at is the one drawn (CursorChoose)
        for (int factor=1;factor<int(CURSOR_FACTOR);factor++) {
            const std::string sized=std::string(ctx->core->GetInstallPath())+"\\addons\\libs\\winxi\\assets\\cursors\\"+style+"@"+char('0'+factor)+".png";
            uint32_t w=0,h=0;
            IDirect3DTexture8* smaller=SkinModule::ReadTexture(device,sized.c_str(),w,h);
            if (!smaller) continue;
            SkinSize z; z.factor=float(factor); z.width=w; z.height=h; z.texture=smaller;
            SkinLook::AddSize(t,z);
        }
        skin->cursor.textures.push_back(t);
        snprintf(skin->cursor.name,sizeof(skin->cursor.name),"%s",style);
        Tint();
        return true;
    }
    static void Colour(char* out,size_t size,const CursorTint& tint,int i) {
        if (tint.on[i]) snprintf(out,size,"%06X",tint.seen[i]); else snprintf(out,size,"the game's");
    }
    // The words after /uihook cursor; the line to say (empty for nothing) in line
    void Command(const char* args,char* line,size_t size) {
        const CursorRequest r=CursorParse(args);
        line[0]=0;
        char a[16],b[16];
        switch (r.verb) {
        case CURSOR_STATUS: {
            Colour(a,sizeof(a),tint,0); Colour(b,sizeof(b),tint,1);
            if (!Loaded()) snprintf(line,size,"[uihook:cursor] the game's own; target %s, sub %s; the arrows over the world %s, at %d%%. /uihook cursor <style> | off | color <target|sub> <RRGGBB|off> | arrows on|off | scale <50-200>.",
                a,b,arrowsHidden ? "not drawn" : "drawn",percent);
            else {
                const SkinTexture& t=skin->cursor.textures.front();
                snprintf(line,size,"[uihook:cursor] %s: %u draws made with it, %u of them recoloured (target %s, sub %s)%s; the arrows over the world %s, at %d%%.",
                    skin->cursor.name,t.drawn,t.recoloured,a,b,t.matched ? "" : "; the game's cursor not drawn yet",arrowsHidden ? "not drawn" : "drawn",percent);
            }
            return;
        }
        case CURSOR_LOAD: {
            std::string why;
            if (!Load(r.style,why)) { snprintf(line,size,"[uihook:cursor] %s: %s; the cursor is as it was.",r.style,why.c_str()); return; }
            if (!r.quiet) snprintf(line,size,"[uihook:cursor] %s drawn in place of the game's cursor.",r.style);
            return;
        }
        case CURSOR_OFF: {
            const bool was=Loaded();
            skin->ReleaseCursor();
            if (!r.quiet) snprintf(line,size,was ? "[uihook:cursor] off; the game's own cursor (or the skin's)." : "[uihook:cursor] no cursor loaded.");
            return;
        }
        case CURSOR_COLOUR:
            tint.on[r.which]=r.on; tint.seen[r.which]=r.rgb;
            Tint();
            Colour(a,sizeof(a),tint,r.which);
            if (!r.quiet) snprintf(line,size,"[uihook:cursor] %s: %s%s.",r.which ? "sub" : "target",a,Loaded() ? "" : ", once a cursor is loaded");
            return;
        case CURSOR_ARROWS:
            arrowsHidden=!r.on;
            if (!r.quiet) snprintf(line,size,"[uihook:cursor] the arrows over the world %s.",arrowsHidden ? "not drawn" : "drawn");
            return;
        case CURSOR_SCALE:
            percent=r.percent;
            if (!r.quiet) snprintf(line,size,"[uihook:cursor] the arrows over the world at %d%% of their size.",percent);
            return;
        default:
            snprintf(line,size,"[uihook:cursor] not understood (%s). /uihook cursor <style> | off | color <target|sub> <RRGGBB|off> | arrows on|off | scale <50-200> [quiet].",r.why);
            return;
        }
    }
};
