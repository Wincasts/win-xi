// /uihook cursor as it draws (cursor.h): a name's sheets (and its style's plain art, for the sub-target) read with the
// skin's reader and made the cursor look's textures, which the skin's swap draws in place of the game's cursor, the
// sheet and the art for each draw picked there (SkinModule::Begin); its colours given to every sheet as the skin's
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
    // The tint given to every sheet loaded, as its colour rules: the plain art's too, so target and sub are seen as
    // chosen whichever art draws them
    void Tint() {
        if (!Loaded()) return;
        for (auto& t:skin->cursor.textures) t.colours=CursorColours(tint);
    }
    // One sheet of a name, at each size there (CursorFile): the largest must be there, or there is no such sheet;
    // false where it is not
    bool ReadSheet(IDirect3DDevice8* device,const char* name,int sheet,SkinTexture& t,std::string& path) {
        const std::string folder=std::string(ctx->core->GetInstallPath())+"\\addons\\libs\\winxi\\assets\\cursors\\";
        char file[CURSOR_NAME+16];
        CursorFile(file,sizeof(file),name,sheet,int(CURSOR_FACTOR));
        path=folder+file;
        uint32_t width=0,height=0;
        IDirect3DTexture8* texture=SkinModule::ReadTexture(device,path.c_str(),width,height);
        if (!texture) return false;
        t=SkinTexture(); t.hash=CURSOR_HASH;
        SkinSize size; size.factor=CURSOR_FACTOR; size.width=width; size.height=height; size.texture=texture;
        SkinLook::AddSize(t,size);
        // the same picture at 1 to 3 times the game's (<name>@1.png ...), where they are there: the one nearest the
        // size it is drawn at is the one drawn (CursorChoose)
        for (int factor=1;factor<int(CURSOR_FACTOR);factor++) {
            CursorFile(file,sizeof(file),name,sheet,factor);
            uint32_t w=0,h=0;
            IDirect3DTexture8* smaller=SkinModule::ReadTexture(device,(folder+file).c_str(),w,h);
            if (!smaller) continue;
            SkinSize z; z.factor=float(factor); z.width=w; z.height=h; z.texture=smaller;
            SkinLook::AddSize(t,z);
        }
        return true;
    }
    // Every sheet of a name there one after another from its first (CursorSheetCount), into sheets
    void ReadSheets(IDirect3DDevice8* device,const char* name,std::vector<SkinTexture>& sheets,std::string& first) {
        for (int sheet=0;sheet<CURSOR_SHEETS;sheet++) {
            SkinTexture t; std::string path;
            if (!ReadSheet(device,name,sheet,t,path)) { if (!sheet) first=path; break; }
            sheets.push_back(t);
        }
    }
    // <install>\addons\libs\winxi\assets\cursors\<name>.png and its other sheets made the cursor's pictures, with its
    // style's plain art for the sub-target where the name has a palette, the ones before let go where it is read;
    // false and why where it cannot be
    bool Load(const char* name,std::string& why) {
        auto* device=ctx->Device();
        if (!device) { why="no device yet"; return false; }
        std::vector<SkinTexture> art,plain; std::string first;
        ReadSheets(device,name,art,first);
        if (art.empty()) { why=first+" could not be read"; return false; }
        char style[CURSOR_NAME+1];
        if (CursorPlainName(name,style,sizeof(style))) ReadSheets(device,style,plain,first);
        skin->ReleaseCursor();
        for (auto& t:art) skin->cursor.textures.push_back(t);
        for (auto& t:plain) skin->cursor.textures.push_back(t);
        skin->cursorSheets.art=unsigned(art.size()); skin->cursorSheets.plain=unsigned(plain.size());
        snprintf(skin->cursor.name,sizeof(skin->cursor.name),"%s",name);
        Tint();
        return true;
    }
    // What is loaded, for the status: "fang-gold, 4 sheets, the sub-target in fang's plain art (4 sheets)"
    void Describe(char* out,size_t size) const {
        const CursorSheets& s=skin->cursorSheets;
        char style[CURSOR_NAME+1]="";
        const bool coloured=CursorPlainName(skin->cursor.name,style,sizeof(style));
        if (s.plain) snprintf(out,size,"%s, %u sheet%s, the sub-target in %s's plain art (%u sheet%s)",skin->cursor.name,s.art,s.art==1 ? "" : "s",style,s.plain,s.plain==1 ? "" : "s");
        else snprintf(out,size,"%s, %u sheet%s%s%s%s",skin->cursor.name,s.art,s.art==1 ? "" : "s",coloured ? ", no plain art (" : "",coloured ? style : "",coloured ? ") for the sub-target" : "");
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
            if (!Loaded()) snprintf(line,size,"[uihook:cursor] the game's own; target %s, sub %s; the arrows over the world %s, at %d%%. /uihook cursor <name> | off | color <target|sub> <RRGGBB|off> | arrows on|off | scale <50-200>.",
                a,b,arrowsHidden ? "not drawn" : "drawn",percent);
            else {
                uint32_t drawn=0,recoloured=0;
                for (auto& t:skin->cursor.textures) { drawn+=t.drawn; recoloured+=t.recoloured; }
                char what[160]; Describe(what,sizeof(what));
                snprintf(line,size,"[uihook:cursor] %s: %u draws made with it, %u of them recoloured (target %s, sub %s)%s; the arrows over the world %s, at %d%%.",
                    what,drawn,recoloured,a,b,skin->cursor.textures.front().matched ? "" : "; the game's cursor not drawn yet",arrowsHidden ? "not drawn" : "drawn",percent);
            }
            return;
        }
        case CURSOR_LOAD: {
            std::string why;
            if (!Load(r.style,why)) { snprintf(line,size,"[uihook:cursor] %s: %s; the cursor is as it was.",r.style,why.c_str()); return; }
            char what[160]; Describe(what,sizeof(what));
            if (!r.quiet) snprintf(line,size,"[uihook:cursor] %s drawn in place of the game's cursor.",what);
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
            snprintf(line,size,"[uihook:cursor] not understood (%s). /uihook cursor <name> | off | color <target|sub> <RRGGBB|off> | arrows on|off | scale <50-200> [quiet].",r.why);
            return;
        }
    }
};
