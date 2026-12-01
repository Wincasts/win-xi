-- winchat's Info Panel tab: three sub-tabs, Panel (where the panel is and how big), Content (what its slots
-- show, the Second Panel's and Window 2's panel's slots, the timetable's lines and the timers' list) and Look (text, icons
-- and where they go). Every setting is a described row (winxi 65); their specs, choices and sentences are made once,
-- here. The Second Panel's and Window 2's panel's own settings are their switches and their slots: their size, place,
-- separators and icons are the first's.
local imgui=require('imgui')
local widgets=require('winxi.widgets')
local rows=require('winxi.infopanel.panel_settings')
local fields=require('winxi.infopanel.fields')
local panel=require('winxi.infopanel.panel')
local M={}
local anchorChoices -- { key = its index, label }, from chat.Anchors, made once
local function AnchorChoices()
    if anchorChoices==nil then
        anchorChoices={}
        for i,name in ipairs(require('winxi.infopanel.chat').Anchors) do anchorChoices[i]={key=i,label=name} end
    end
    return anchorChoices
end
local iconChoices -- Default (Gems), then the sets found in their folders; looked for afresh as the list opens
local function IconSets()
    local list={{key='',label='Default (Gems)'}}
    for _,set in ipairs(require('winxi.infopanel.icons').Sets()) do list[#list+1]={key=set.key,label=set.label} end
    iconChoices=list
    return list
end
local fontSpec={theme='Chat Font',description='The panel\'s font. Chat Font is the chat\'s.'}
local fontSizeSpec={max=48,theme='Chat Size',description='How large the panel\'s text is. Chat Size is the chat\'s.'}
local iconSetSpec={onOpen=IconSets}
local scaleSpec={float=true,format='%.2fx'}
local widthSpec,heightSpec={},{} -- their format says what 0 means
-- Offset and Position: two whole numbers in one row, across and down, as every winxi addon's Position; each of the
-- pair is a setting of its own ({ n }), kept within low and high
local pair,pairSpec={0,0},{indent=true}
local function Pair(name,sentence,across,down,low,high,id)
    pair[1],pair[2]=across[1],down[1]
    if not widgets.Numbers(name,sentence,pair,id,pairSpec) then return false end
    across[1]=math.max(low,math.min(high,math.floor(tonumber(pair[1]) or across[1])))
    down[1]=math.max(low,math.min(high,math.floor(tonumber(pair[2]) or down[1])))
    return true
end
local underEnable={} -- Anchor and Window 2 Panel, under Enable Info Panel
local underAttach={} -- Second Panel: only with the panel on and attached
local secondParent={false}
local lineRows={} -- a timetable line's key -> its row's name and id
local lineSentence='Its next departures show in the tooltip on the zone name.'
local function LineRow(line)
    local row=lineRows[line.key]
    if row==nil then
        row={name=('%s To %s'):format(line.from,line.to),id='##chatbox.panel.timetable.'..line.key}
        lineRows[line.key]=row
    end
    return row
end
local window2Prefix,secondPrefix,firstPrefix='##chatbox.panel.window2.','##chatbox.panel.second.','##chatbox.panel.'
local function PanelTab(options,Changed,service)
    local p=options.layout
    if widgets.Header('Panel',true) then
        if widgets.Check('Enable Info Panel','Shows a bar of time, place and weather by the chat. /winchat panel switches it too.',p.enabled,'##chatbox.panel.enabled') then Changed() end
        underEnable.parent=p.enabled
        local chosen=widgets.Dropdown('Anchor','Bottom puts the panel under the chat. Top puts it over the chat.',AnchorChoices(),options.anchor[1],'##chatbox.panel.anchor',underEnable)
        if chosen~=nil then options.anchor[1]=chosen; Changed() end
        secondParent[1]=p.enabled[1] and p.attached[1]
        underAttach.parent=secondParent
        if widgets.Check('Second Panel','Adds a panel on the other side of the chat from Anchor.',options.second.enabled,'##chatbox.panel.second',underAttach) then Changed() end
        if widgets.Check('Window 2 Panel','Adds a panel under Window 2 while the two windows sit side by side.',options.window2.enabled,'##chatbox.panel.window2',underEnable) then Changed() end
    end
    imgui.BeginDisabled(not p.enabled[1])
    if widgets.Header('Size And Place') then
        if widgets.Check('Attach To Chat','Keeps the panel against the chat. Off, it stays where you place it.',p.attached,'##chatbox.panel.attached') then Changed() end
        if p.attached[1] then
            if Pair('Offset','Moves the panel right and down from its place by the chat.',p.offsetX,p.offsetY,-2048,2048,'##chatbox.panel.offset') then Changed() end
        else
            if Pair('Position','Where the panel\'s top-left corner is on the screen.',p.x,p.y,-4096,8192,'##chatbox.panel.position') then Changed() end
        end
        widgets.Gap()
        widthSpec.format=p.width[1]==0 and 'Chat Width' or '%d px'
        if widgets.Slider('Width','How wide the panel is. At 0 it is as wide as the chat.',p.width,0,4096,'##chatbox.panel.width',widthSpec) then Changed() end
        heightSpec.format=p.height[1]==0 and 'Automatic' or '%d px'
        if widgets.Slider('Height','How tall the panel is. Automatic fits the input bar or the text.',p.height,0,512,'##chatbox.panel.height',heightSpec) then Changed() end
        if widgets.Slider('Padding','The room between the panel\'s edge and its words.',p.padding,1,32,'##chatbox.panel.padding',widgets.Pixels) then Changed() end
    end
    imgui.EndDisabled()
    -- the game's clock and compass are hidden with or without the panel
    if widgets.Header('Game Clock And Compass') then
        if widgets.Check('Hide Game Clock','Hides the game default clock and its icons. /winchat clock switches it too.',options.hideClock,'##chatbox.panel.hideClock') then Changed() end
        if widgets.Check('Hide Compass','Hides the game default compass and radar. /winchat compass switches it too.',options.hideCompass,'##chatbox.panel.hideCompass') then Changed() end
    end
    imgui.BeginDisabled(not p.enabled[1])
    if widgets.Header('Separators',false,true) then rows.Separators(p,Changed) end
    imgui.EndDisabled()
    widgets.Status(service.Status())
end
local function Timetable(options,Changed)
    local schedule=require('winxi.infopanel.schedule')
    local lines=schedule.Lines()
    if not lines then widgets.Note('The timetable\'s tables are missing: update Winxi.'); return end
    local group,open=nil,false
    for index,line in ipairs(lines) do
        if line.group~=group then group=line.group; open=widgets.SubHeader(group,index==1) end
        if open then
            local value=options.timetable[line.key]
            if not value then value={true}; options.timetable[line.key]=value end
            local row=LineRow(line)
            if widgets.Check(row.name,lineSentence,value,row.id) then Changed() end
        end
    end
    widgets.EndSub()
    widgets.Gap()
    if widgets.Action('Every Line','Ticks every line.','All##chatbox.panel.timetable') then for _,line in ipairs(lines) do options.timetable[line.key][1]=true end; Changed() end
    if widgets.Action('No Lines','Unticks every line.','None##chatbox.panel.timetable') then for _,line in ipairs(lines) do options.timetable[line.key][1]=false end; Changed() end
end
local function ContentTab(options,Changed)
    local p,second,other=options.layout,options.window2,options.second
    local secondOn,otherOn=second.enabled[1],other.enabled[1]
    imgui.BeginDisabled(not p.enabled[1])
    local first=true
    if fields.Uses(panel.Format(p),'exp') or (secondOn and fields.Uses(panel.Format(second),'exp'))
        or (otherOn and fields.Uses(panel.Format(other),'exp')) then
        if widgets.Header('Experience',true) then
            if widgets.Action('Reset EXP Per Hour','Starts the count again from now. /winchat panel reset does it too.','Reset##chatbox.panel.expReset') then
                require('winxi.infopanel.exp').Reset(); Changed()
            end
        end
        first=false
    end
    for i,name in ipairs(panel.Names) do
        if widgets.Header(name..' Data Slot',first) then rows.Slot(p,i,fields,Changed,firstPrefix) end
        first=false
    end
    if otherOn and widgets.Header('Second Panel',false,true) then
        for i,name in ipairs(panel.Names) do
            if widgets.SubHeader(name..' Data Slot',i==1) then rows.Slot(other,i,fields,Changed,secondPrefix) end
        end
        widgets.EndSub()
    end
    if secondOn and widgets.Header('Window 2 Panel',false,true) then
        for i,name in ipairs(panel.Names) do
            if widgets.SubHeader(name..' Data Slot',i==1) then rows.Slot(second,i,fields,Changed,window2Prefix) end
        end
        widgets.EndSub()
    end
    if widgets.Header('Ships And Airships',false,true) then Timetable(options,Changed) end
    if widgets.Header('Timers') then
        if widgets.Check('Pickup Timers','Lists your ENM, Assault, Limbus and Dynamis waits under the calendar. /winchat timers lists them too.',options.showTimers,'##chatbox.panel.showTimers') then Changed() end
    end
    imgui.EndDisabled()
end
local function LookTab(options,Changed)
    imgui.BeginDisabled(not options.layout.enabled[1])
    if widgets.Header('Text',true) then
        if widgets.FontFile(options,'fontFile','##chatbox.panel.font',fontSpec) then Changed() end
        if widgets.FontSize(options,'fontSize','##chatbox.panel.fontSize',fontSizeSpec) then Changed() end
        if widgets.Color('Text Color','The colour of the panel\'s text.',options.textColor,'##chatbox.panel.textColor') then Changed() end
    end
    if widgets.Header('Icons') then
        local chosen=widgets.Dropdown('Icon Set','Gems draws the days as gemstones. Classic looks like the game default icons.',iconChoices or IconSets(),options.iconSet,'##chatbox.panel.iconSet',iconSetSpec)
        if chosen~=nil then options.iconSet=chosen; require('winxi.infopanel.icons').Forget(); Changed() end
        if widgets.Slider('Icon Scale','How big the day and weather icons are, against the text.',options.iconScale,0.5,3,'##chatbox.panel.iconScale',scaleSpec) then Changed() end
        if widgets.Slider('Icon Offset','Moves the icons up or down on their row.',options.iconOffset,-10,10,'##chatbox.panel.iconOffset',widgets.Pixels) then Changed() end
        if widgets.Slider('Weather Scale','How big the weather icon is, on top of Icon Scale.',options.weatherScale,0.5,3,'##chatbox.panel.weatherScale',scaleSpec) then Changed() end
    end
    if widgets.Header('Icon Placement',false,true) then rows.IconPlacement(options.layout,Changed) end
    imgui.EndDisabled()
end
function M.Draw(options,service,save)
    local function Changed() service.Invalidate(); save() end
    if not imgui.BeginTabBar('chatbox.infopanel.tabs',ImGuiTabBarFlags_NoCloseWithMiddleMouseButton) then return end
    -- each sub-tab its own group of folded sections, apart from winchat's Text and the others of that name
    local function Tab(label,draw)
        if imgui.BeginTabItem(label..'##chatbox.infopanel') then
            if widgets.BeginLabels then widgets.BeginLabels('chatbox.infopanel.'..label) end
            draw(options,Changed,service); widgets.EndSub(); imgui.EndTabItem()
        end
    end
    Tab('Panel',PanelTab); Tab('Content',ContentTab); Tab('Look',LookTab)
    imgui.EndTabBar()
end
return M
