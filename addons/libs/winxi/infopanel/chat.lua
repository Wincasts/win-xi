-- Optional winchat info-panel attachment. Draw on the host's list before its border/title;
-- Claims the clock and compass slots only to hide them.
local panel = require('winxi.infopanel.panel')
local fields = require('winxi.infopanel.fields')
local sourceModel = require('winxi.infopanel.source')
local timersModel = require('winxi.infopanel.timers')
local M = {}
-- Window 2's own panel, under the second log while the two sit side by side. Only its switch and its three
-- data slots are its own; its size, padding, separators and icon nudges are the first panel's (M.Window2Layout).
-- Off to start.
local window2Slots={{'{weather}',1},{'{level}  {exp}',2},{'{rate}',3}}
function M.Window2Defaults()
    local slots={}
    for i,s in ipairs(window2Slots) do slots[i]={format=s[1],align={s[2]},weight={1}} end
    return {enabled={false},slots=slots}
end
-- What the second panel is drawn with: the first panel's values (looked up through it), its own switch and
-- slots over them. Always attached to its log, at the first's offsets while that is attached and at none while
-- it is placed by X and Y (whose place would be the first's own); no day or weather icon placed for it, as the
-- first has them (a {dayicon} or {weathericon} typed in its slots is still drawn). One per options table, its
-- own values renewed on each call.
local window2Views=setmetatable({},{__mode='k'})
function M.Window2Layout(options)
    local view=window2Views[options]
    if view==nil then
        view={attached={true},offsetX={0},offsetY={0},dayPlace={1},weatherPlace={1}}
        setmetatable(view,{})
        window2Views[options]=view
    end
    local first=options.layout
    getmetatable(view).__index=first
    view.enabled,view.slots=options.window2.enabled,options.window2.slots
    local attached=first.attached[1]
    view.offsetX[1]=attached and first.offsetX[1] or 0
    view.offsetY[1]=attached and first.offsetY[1] or 0
    return view
end
-- The Second Panel: a panel on the side of the chat opposite Anchor (over it at the Bottom, under it at the Top),
-- while the first is attached. Like Window 2's, only its switch and its three data slots are its own. Off to start.
local secondSlots={{'{grid}',1},{'{weather}',2},{'{level}  {tnl}',3}}
function M.SecondDefaults()
    local slots={}
    for i,s in ipairs(secondSlots) do slots[i]={format=s[1],align={s[2]},weight={1}} end
    return {enabled={false},slots=slots}
end
-- What the Second Panel is drawn with: the first panel's values (looked up through it), its own switch and slots
-- over them; attached, at the first's offsets, no day or weather icon placed for it (a {dayicon} or {weathericon}
-- typed in its slots is still drawn). One per options table, its own values renewed on each call.
local secondViews=setmetatable({},{__mode='k'})
function M.SecondLayout(options)
    local view=secondViews[options]
    if view==nil then
        view={attached={true},dayPlace={1},weatherPlace={1}}
        setmetatable(view,{})
        secondViews[options]=view
    end
    getmetatable(view).__index=options.layout
    view.enabled,view.slots=options.second.enabled,options.second.slots
    return view
end
M.Anchors={'Top','Bottom'} -- where attached panels sit: on the upper log, or under the logs (and the open input)
function M.Defaults()
    local p=panel.Defaults()
    p.enabled[1]=false -- opt in; installing an update never adds a duplicate clock panel
    p.slots[1].format='{time} | {zone}'
    return {layout=p,window2=M.Window2Defaults(),second=M.SecondDefaults(),anchor={2},hideClock={false},hideCompass={false},fontFile='',fontSize={0},textColor={1,1,1,1},
        iconSet='gems',iconScale={1},iconOffset={0},weatherScale={1},timetable=M.TimetableDefaults(),
        showTimers={true}} -- Pickup Timers; the waits known (timers) are made by Complete, each options table its own
end
-- Which lines of the ships' and airships' timetable are shown: every line the tables have, on to begin with,
-- each a { bool } the settings' checkbox binds to
function M.TimetableDefaults(found)
    local lines={}
    local ok,schedule=pcall(require,'winxi.infopanel.schedule')
    for _,line in ipairs(ok and schedule.Lines() or {}) do
        local value=type(found)=='table' and found[line.key] or nil
        if type(value)=='table' then value=value[1] end
        lines[line.key]={value~=false}
    end
    return lines
end
local function Number(value,low,high,fallback)
    value=tonumber(value)
    if not value or value~=value or math.abs(value)==math.huge then value=fallback end
    return math.max(low,math.min(high,value))
end
function M.Complete(options)
    local defaults=M.Defaults()
    if type(options)~='table' then options=defaults end
    if type(options.layout)~='table' then options.layout=defaults.layout end
    if options.layout.enabled == nil then options.layout.enabled={false} end
    panel.Complete(options.layout)
    -- Window 2's panel keeps only its switch and slots: the layout and icon placement it once had of its own
    -- (before winchat 0.25) are dropped, the first panel's used in their place
    local window2=options.window2
    if type(window2)~='table' then window2=M.Window2Defaults() end
    if type(window2.enabled)~='table' then window2.enabled={false} end
    window2.enabled[1]=window2.enabled[1]==true
    options.window2={enabled=window2.enabled,slots=window2.slots}
    panel.CompleteSlots(options.window2,M.Window2Defaults().slots)
    local second=options.second
    if type(second)~='table' then second=M.SecondDefaults() end
    if type(second.enabled)~='table' then second.enabled={false} end
    second.enabled[1]=second.enabled[1]==true
    options.second={enabled=second.enabled,slots=second.slots}
    panel.CompleteSlots(options.second,M.SecondDefaults().slots)
    for _,key in ipairs({'hideClock','hideCompass'}) do
        if type(options[key])~='table' then options[key]={false} end
        options[key][1]=options[key][1]==true
    end
    if type(options.anchor)~='table' then options.anchor={2} end
    options.anchor[1]=options.anchor[1]==1 and 1 or 2
    -- the game's action menus are no longer moved above the panel (Anchor Above Info Panel, removed)
    options.anchorMenus=nil
    if type(options.fontFile)~='string' then options.fontFile='' end
    if type(options.iconSet)~='string' then options.iconSet='gems' end
    for key,range in pairs({fontSize={0,48},iconScale={0.5,3},iconOffset={-10,10},weatherScale={0.5,3}}) do
        if type(options[key])~='table' then options[key]=defaults[key] end
        options[key][1]=Number(options[key][1],range[1],range[2],defaults[key][1])
    end
    options.fontSize[1]=math.floor(options.fontSize[1])
    options.outline=nil -- the text's edge is the theme's Text Outline now
    if type(options.textColor)~='table' then options.textColor=defaults.textColor end
    for i=1,4 do options.textColor[i]=Number(options.textColor[i],0,1,1) end
    options.timetable=M.TimetableDefaults(options.timetable)
    if type(options.showTimers)~='table' then options.showTimers={true} end
    options.showTimers[1]=options.showTimers[1]~=false
    -- the waits known (winxi.infopanel.timers), the character's own: never a table of the defaults, which every
    -- character's settings may be made from
    options.timers=timersModel.Complete(options.timers)
    return options
end
-- Anchored to the bottom, the lowest log owns the attachment: the primary (under a stacked split, or
-- beside one). To the top, the upper: a split stacked over the primary; side by side, the primary.
-- The split alone while the primary is hidden (passed as nil, as a split at zero lines is).
function M.Host(primary,split,top)
    if not primary then return split,1 end
    if top and split and split.bottom<=primary.top+2 and split.left<primary.left+primary.width
        and split.left+split.width>primary.left then return split,1 end
    return primary,0
end
-- Two logs side by side (not one stacked over the other): where Window 2 can have its own panel.
function M.Beside(primary,split)
    return primary~=nil and split~=nil and not (split.bottom<=primary.top+2
        and split.left<primary.left+primary.width and split.left+split.width>primary.left)
end
-- The layouts drawn this frame: the first's on its host, Window 2's on the second log beside it (both on the side
-- Anchor puts them), and the Second Panel's, last, on the other side's host while the first is attached. Each with
-- top: over its host, or under it.
function M.Layouts(options,primary,split)
    if not options.layout.enabled[1] then return {} end
    local top=options.anchor[1]==1
    local host,slot=M.Host(primary,split,top)
    if not host then return {} end
    local list={{p=options.layout,host=host,slot=slot,top=top}}
    if options.window2.enabled[1] and M.Beside(primary,split) then list[2]={p=M.Window2Layout(options),host=split,slot=1,top=top} end
    if options.second.enabled[1] and options.layout.attached[1] then
        local otherHost,otherSlot=M.Host(primary,split,not top)
        list[#list+1]={p=M.SecondLayout(options),host=otherHost,slot=otherSlot,top=not top,second=true}
    end
    return list
end
local function Formats(options)
    local format=panel.Format(options.layout)
    if options.window2.enabled[1] then format=format..'  '..panel.Format(options.window2) end
    if options.second.enabled[1] and options.layout.attached[1] then format=format..'  '..panel.Format(options.second) end
    return format
end
function M.Bounds(p,host,inputHeight,fontSize,contentHeight,top)
    local width=p.width[1]>0 and math.max(32,p.width[1]) or host.width
    local height=p.height[1]>0 and math.max(8,p.height[1]) or math.max(inputHeight or 0,contentHeight+2*p.padding[1])
    local x,y=p.x[1],p.y[1]
    if p.attached[1] then
        -- Top: flush over the host, its border/title drawn after so the title stays legible at the seam.
        -- Bottom: where the host's bottom was; chat is lifted by the panel's height to sit wholly above it.
        x=host.left+p.offsetX[1]
        y=(top and host.top or host.bottom)-height+p.offsetY[1]
    end
    return {left=x,top=y,width=width,height=height}
end
function M.New(deps)
    deps=deps or {}
    local source=deps.source or sourceModel.New(deps)
    local samples,nextSample=nil,0
    local sampled={} -- the layout each sample was built for
    local service={}
    local hoveredText,hoveredSlot,drawingSlot
    local captures={}
    local hoveredOptions
    local function Tooltip(text) hoveredText,hoveredSlot=text,drawingSlot end
    function service.Invalidate() samples,nextSample=nil,0 end
    function service.BeginFrame()
        hoveredText,hoveredSlot=nil,nil
        captures[0],captures[1]=false,false
    end
    -- Shown after the native captures, never inside a captured log/panel draw list. Every one alike, drawn with
    -- winxi.infopanel.tips: a title, facts as dim labels and their values, sections under a line and a dim
    -- heading. The day's ({ day = card }) and the weather's ({ weather = card }, its forecast a section) by
    -- tips.Card; a calendar ({ calendar = month }) by winxi.infopanel.calendar, the day pictures of the Icon Set
    -- across its top and the theme's tooltip colours for today, the days gone and the neighbouring months'
    -- days, its timers a section; the ships' and airships' timetable ({ schedule = timetable, title = the
    -- zone, pairs = its sub-zone }) by winxi.infopanel.schedule, a section under the zone, the zone's own lines
    -- over the same colour. Words alone (a string) are written as they are. Every one is as wide as its
    -- longest line: the theme's tooltip width, which winxi.tooltip wraps words at, is set aside (the
    -- forecast's days and the timetable's rows are lines of their own).
    local calendarStyle={}
    local tips=require('winxi.infopanel.tips')
    local function Body(imgui,shown)
        if shown.calendar then
            local calendar=deps.calendar or require('winxi.infopanel.calendar')
            local icons=deps.icons or require('winxi.infopanel.icons')
            local set=hoveredOptions and hoveredOptions.iconSet or 'gems'
            calendarStyle.icon=function(weekday) return icons.Day(set,weekday) or icons.Day('gems',weekday) end
            calendar.Draw(imgui,shown.calendar,calendarStyle)
        elseif shown.schedule then
            local schedule=deps.schedule or require('winxi.infopanel.schedule')
            local header=shown.title~=nil or shown.pairs~=nil
            if shown.title then tips.Title(imgui,shown.title) end
            if shown.pairs then tips.Pairs(imgui,shown.pairs,calendarStyle) end
            calendarStyle.section=header
            schedule.Draw(imgui,shown.schedule,calendarStyle)
            calendarStyle.section=nil
        else
            tips.Card(imgui,shown.day or shown.weather,calendarStyle)
        end
    end
    function service.Tooltip()
        if not hoveredText or not captures[hoveredSlot] then return end
        if type(hoveredText)=='table' and not (hoveredText.calendar or hoveredText.schedule or hoveredText.day or hoveredText.weather) then return end
        local tooltip=require('winxi.tooltip')
        if not tooltip.Begin() then return end
        local imgui=require('imgui')
        imgui.PushTextWrapPos(-1) -- no wrapping: the box fits the longest line
        local ok,err=true,nil
        if type(hoveredText)~='table' then
            imgui.Text(hoveredText)
        else
            local theme=require('winxi.theme')
            local shared=theme.Shared and theme.Shared() or {}
            local text=shared.TooltipTextColor or {1,1,1,1}
            -- the same two tables every frame, their values renewed
            local dim,faint=calendarStyle.dim or {},calendarStyle.faint or {}
            dim[1],dim[2],dim[3],dim[4]=text[1],text[2],text[3],(text[4] or 1)*0.55
            faint[1],faint[2],faint[3],faint[4]=text[1],text[2],text[3],(text[4] or 1)*0.3
            calendarStyle.dim,calendarStyle.faint=dim,faint
            calendarStyle.highlight=shared.TooltipBorderColor
            ok,err=pcall(Body,imgui,hoveredText)
        end
        imgui.PopTextWrapPos()
        tooltip.End()
        if not ok then error(err,0) end
    end
    -- another character (or the settings loaded again): the timers' key item baseline begins again
    function service.Reset() service.BeginFrame(); service.Invalidate(); source.Reset(); timersModel.ResetAll() end
    -- Hide Game Clock and Hide Compass: an empty replacement in uihook's clock or compass slot, renewed
    -- each frame. The clock's takes its text, and HideIcons its day and weather icons with it; the game
    -- still runs both, so the grid and weather stay readable. nil options (or off) gives each back at once.
    local hud={clock={key='hideClock',slot='Clock'},compass={key='hideCompass',slot='Compass'}}
    function service.Hud(options)
        for name,h in pairs(hud) do
            if not options or not options[h.key][1] then
                if h.hook then h.hook.Stop() end
            else
                if not h.hook then
                    local ok,module=pcall(require,'winxi.nativehud')
                    if ok then
                        h.hook=deps[name] or module.new(module[h.slot])
                        h.mask=name=='clock' and (module.HideDay or 1)+(module.HideWeather or 2) or nil
                    end
                end
                if not h.hook then h.reason='Update Winxi to hide the game\'s '..name..'.'
                elseif h.hook.Begin() then
                    if h.mask then h.hook.HideIcons(h.mask) end
                    -- not nativehud's Status: an empty replacement is never stamped as drawn, so it would read as failed
                    h.reason=name=='clock' and 'hidden: its text and icons, through uihook\'s clock slot.'
                        or 'hidden, with its radar, through uihook\'s compass slot.'
                else h.reason=h.hook.Status() end
            end
        end
    end
    function service.HudStatus(options,name)
        local h=hud[name]
        if not options[h.key][1] then return 'shown.' end
        return h.reason or 'waiting for uihook.'
    end
    function service.Status() return source.Status() or 'Panel follows compact chat, independently of native clock visibility.' end
    function service.Captured(attachment,slot,captured)
        captures[slot]=captured
    end
    -- The area the player is in, for a key item table heard before any 0x00A since the load
    local function Area()
        if deps.zone then return deps.zone() end
        local ok,id=pcall(function() return AshitaCore:GetMemoryManager():GetParty():GetMemberZone(0) end)
        return ok and tonumber(id) or nil
    end
    -- true when a wait the timers keep has changed: the host saves the settings then. The timers follow the
    -- packets with the panel off, or their list hidden, as well.
    function service.Packet(options,id,data)
        local changed=false
        if type(options.timers)=='table' and (id==0x00a or id==0x00b or id==0x055 or id==0x032 or id==0x034 or id==0x05c) then
            local ok,result=pcall(timersModel.Packet,options.timers,id,data,os.time(),id==0x055 and Area() or nil)
            changed=ok and result==true
            if changed then nextSample=0 end
        end
        local enabled=options.layout.enabled[1]
        if not enabled and id~=0x00a and id~=0x00b and id~=0x057 then return changed end
        local format=enabled and id==0x02D and Formats(options) or ''
        source.Packet(id,data,format,enabled)
        if id==0x00a or id==0x00b or id==0x057 then service.Invalidate() end
        return changed
    end
    -- A packet the client sends: the option chosen in an event, for the ENM timer NPCs' waits
    function service.Outgoing(options,id,data)
        if id==0x05b and type(options.timers)=='table' then pcall(timersModel.Outgoing,options.timers,id,data) end
    end
    -- floor: where attached panels end, while the input is open its bottom (the input is lifted to sit
    -- on them); nil, each host's bottom.
    function service.Prepare(options,primary,split,inputHeight,chatFontSize,chatFontFile,floor)
        local layouts=M.Layouts(options,primary,split)
        if #layouts==0 then return nil end
        local now=os.clock()
        -- the fields read four times a second (at once for another set of layouts); where they cannot be read,
        -- tried again then, not every frame
        local stale=samples and #samples~=#layouts
        for i,l in ipairs(layouts) do stale=stale or (samples and sampled[i]~=l.p) end
        if now>=nextSample or stale then
            nextSample=now+0.25
            local context=source.Context(Formats(options),now)
            if not context then samples=nil; return nil end
            local icons=deps.icons or require('winxi.infopanel.icons')
            context.dayIcon=icons.Day(options.iconSet,context.weekday) or icons.Day('gems',context.weekday)
            context.weatherIcon=icons.Weather(options.iconSet,context.weatherId) or icons.Weather('gems',context.weatherId)
            context.timetable=options.timetable
            context.timers=options.showTimers[1] and timersModel.Build(options.timers,os.time()) or nil
            samples,sampled={},{}
            for i,l in ipairs(layouts) do samples[i],sampled[i]=panel.Build(l.p,fields,context),l.p end
        end
        if not samples then return nil end
        local size=options.fontSize[1]>0 and options.fontSize[1] or chatFontSize
        local function Content(built)
            local height=size
            for _,group in ipairs(built) do
                for _,s in ipairs(group) do
                    if type(s)=='table' and s.icon then
                        height=math.max(height,size*options.iconScale[1]*(s.kind=='weather' and options.weatherScale[1] or 1))
                    end
                end
            end
            return height
        end
        local fontFile=options.fontFile~='' and options.fontFile or chatFontFile
        local second=layouts[#layouts].second and #layouts or nil -- the Second Panel's index, while it is drawn
        -- The panels placed, the Second Panel's left out when skip is its index. Over the logs, attached panels share
        -- one height, flush over their hosts; under them, attached panels share one height, so side-by-side logs keep
        -- one bottom, and every drawn log is lifted by it to sit wholly above them (the panels over them going up
        -- with it). nil where there is no room for that lift.
        local function Arrange(skip)
            local panels,topLift,bottomLift={},0,0
            for i,l in ipairs(layouts) do
                if i~=skip then
                    local drawn={slot=l.slot,p=l.p,top=l.top,samples=samples[i],rect=M.Bounds(l.p,l.host,inputHeight,chatFontSize,Content(samples[i]),l.top)}
                    panels[#panels+1]=drawn
                    if l.p.attached[1] then
                        if l.top then topLift=math.max(topLift,drawn.rect.height) else bottomLift=math.max(bottomLift,drawn.rect.height) end
                    end
                end
            end
            -- host: the first log under the panels, whose top the lift is measured from
            local logLift,host=bottomLift,nil
            local n=0
            for i,l in ipairs(layouts) do
                if i~=skip then
                    n=n+1
                    if not l.top then host=host or l.host end
                    if l.p.attached[1] then
                        local rect=panels[n].rect
                        if l.top then rect.top,rect.height=l.host.top-topLift+l.p.offsetY[1],topLift
                        else rect.top,rect.height=(floor or l.host.bottom)-bottomLift+l.p.offsetY[1],bottomLift end
                    end
                end
            end
            if bottomLift>0 then
                -- Open, the input is lifted by the panels' height; the logs only as far as clears it
                if floor then logLift=math.max(0,host.bottom-(floor-bottomLift-(inputHeight or 0))) end
                local top=host.top
                if primary and split then top=math.min(primary.top,split.top) end
                top=top-logLift
                if top<0 then return nil end -- no room to lift chat over the panel: no panel
                if logLift>0 then
                    for _,drawn in ipairs(panels) do
                        if drawn.top and drawn.p.attached[1] then drawn.rect.top=drawn.rect.top-logLift end
                    end
                end
            end
            -- the Second Panel never puts a panel off the screen's top
            if second and not skip then
                for _,drawn in ipairs(panels) do
                    if drawn.top and drawn.p.attached[1] and drawn.rect.top<0 then return nil end
                end
            end
            -- lift: the logs'; inputLift: the open input's, onto the panels
            return {slot=panels[1].slot,rect=panels[1].rect,panels=panels,lift=logLift,inputLift=floor and bottomLift or 0,size=size,
                fontFile=fontFile,options=options}
        end
        local attachment=Arrange(nil)
        -- no room with the Second Panel: without it, as with it off
        if not attachment and second then attachment=Arrange(second) end
        return attachment
    end
    local drawOptions={reserve=false} -- filled afresh for each panel drawn
    -- alpha (optional, 0 to 1): how strongly the contents of the panels under the logs are drawn inside their
    -- frames, which stay as they are: for a host that draws something over a panel for a while (winchat's input bar)
    function service.Draw(attachment,slot,alpha)
        if not attachment then return end
        local imgui=require('imgui')
        local fonts=require('winxi.fonts')
        local frame=deps.frame or require('winxi.frame')
        local options=attachment.options
        for _,drawn in ipairs(attachment.panels) do
            if drawn.slot==slot then
                -- alpha is for a panel under the log only, where the input bar is drawn: one over it stays whole
                local alpha=not drawn.top and alpha or nil
                frame.Draw(drawn.rect,function()
                    if alpha and alpha<=0.01 then return end
                    local faded=alpha and alpha<1
                    imgui.PushFont(fonts.Get(attachment.fontFile),attachment.size)
                    drawingSlot=slot
                    hoveredOptions=options
                    drawOptions.tooltip=Tooltip
                    drawOptions.textColor,drawOptions.iconScale=options.textColor,options.iconScale
                    drawOptions.iconOffset,drawOptions.weatherScale=options.iconOffset,options.weatherScale
                    if faded then imgui.PushStyleVar(ImGuiStyleVar_Alpha,alpha) end
                    local ok,err=pcall(panel.Draw,drawn.p,drawn.samples,drawn.rect,drawOptions)
                    if faded then imgui.PopStyleVar() end
                    imgui.PopFont()
                    if not ok then error(err,0) end
                end)
            end
        end
    end
    return service
end
return M
