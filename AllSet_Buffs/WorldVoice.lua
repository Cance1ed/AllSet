local addon,B=...
local G=AllSetCore
local V={}
B.WorldVoice=V

-- Group the Forever and legacy aura IDs. Never infer a city buff from the
-- player's faction, location, target, NPC announcements or chat messages.
V.buffs={
    {key="dragon",name="屠龙者的咆哮",short="龙头",duration=7200,ids={22888,1304452,355363}},
    {key="chief",name="酋长的祝福",short="酋长",duration=3600,ids={16609,1304594,355366}},
    {key="storm",name="暴风城的力量",short="暴风城",duration=3600,refreshBelow=45*60,ids={460939,1304678,460940}},
}
V.tracked={}
for _,buff in ipairs(V.buffs) do
    for _,id in ipairs(buff.ids) do V.tracked[id]=true end
end
V.voices={
    {key="sweet",name="可爱",style="甜美轻快"},
    {key="lady",name="御姐",style="温柔沉稳"},
    {key="valet",name="男侍",style="清朗有礼"},
    {key="boss",name="霸总",style="低沉干练"},
}
local voiceKeys={}
for _,v in ipairs(V.voices) do voiceKeys[v.key]=true end

function V.Config()
    local db=B.DB()
    db.worldVoice=db.worldVoice or {}
    return db.worldVoice
end

function V.Selected()
    return V.Config().enabled==true
end

function V.Enabled()
    return V.Selected() and G.IsModuleEnabled("buffs")
end

function V.Eligible()
    return V.Enabled() and B.Level()<60 and B.Mode()=="level" and B.Zone()~="raid"
        and not UnitIsDeadOrGhost("player")
end

function V.Voice()
    local voice=V.Config().voice
    return voiceKeys[voice] and voice or "sweet"
end

function V.Minutes()
    local mins=tonumber(V.Config().minutes) or 5
    return math.max(1,math.min(30,mins))
end

local preview
local function play(voice,clip)
    if preview and StopSound then pcall(StopSound,preview,60) end
    preview=nil
    local path="Interface\\AddOns\\"..addon.."\\Voices\\"..voice.."_"..clip..".ogg"
    local channel=V.Config().channel=="SFX" and "SFX" or "Master"
    if not PlaySoundFile then return false end
    local ok,started,handle=pcall(PlaySoundFile,path,channel)
    return ok and started~=false,handle
end

local state,waiting,playing={},{}
function V.Preview(voice,clip)
    if playing then G.Toast("正在播报世界增益，请稍后试听。","info");return end
    local ok,handle=play(voice,clip)
    if ok then preview=handle
    else G.Toast("语音未能播放，请检查游戏声音设置和语音文件。","warn") end
end
local function pump()
    if playing then return end
    while #waiting>0 do
        local job=table.remove(waiting,1)
        local entry=state[job.key]
        if entry==job.entry and not entry.missingAt and V.Config()[job.clip]~=false and V.Eligible()
            and (entry.ends==0 or entry.ends>GetTime()) then
            local started,handle=play(V.Voice(),job.clip)
            if started then
                -- Longest bundled line is 2.25 s. A one-shot timer avoids
                -- overlapping lines without a permanent ticker or frame.
                if C_Timer and C_Timer.NewTimer then
                    playing={handle=handle}
                    playing.timer=C_Timer.NewTimer(2.45,function() playing=nil;pump() end)
                    return
                end
            end
        end
    end
end
local function enqueue(key,kind,entry)
    local clip=key.."_"..kind
    if V.Config()[clip]~=false then
        waiting[#waiting+1]={key=key,clip=clip,entry=entry}
    end
end

function V.Reset()
    state,waiting={},{}
    if playing then
        playing.timer:Cancel()
        if playing.handle and StopSound then pcall(StopSound,playing.handle,80) end
        playing=nil
    end
end

local function expiry(scan,buff,now)
    local latest,started
    for _,id in ipairs(buff.ids) do
        local t=scan[id]
        if t and t>now and (not latest or t>latest) then
            latest,started=t,scan.worldStarts and scan.worldStarts[id]
        elseif t==0 and not latest then latest=0 end
    end
    -- Some login snapshots omit duration or report only the time left.
    -- In either case a partial timer cannot be a brand new full-length buff.
    if latest and latest>0 then started=math.min(started or latest,latest-buff.duration) end
    return latest,started
end

-- The existing buff listener owns the wake-up timer. Only a transition to
-- present, a substantial refresh or a crossing of the warning boundary counts.
function V.Update(scan,now)
    if not V.Eligible() then
        if next(state) or playing then V.Reset() end
        return
    end
    if scan.restricted then return end
    local threshold=60*V.Minutes()
    local delay
    for _,buff in ipairs(V.buffs) do
        local key=buff.key
        local finish,started=expiry(scan,buff,now)
        local prev=state[key]
        if finish then
            local due=finish>0 and finish-now<=threshold
            local refreshed=prev and prev.ends and prev.ends>0 and finish>prev.ends+30
            local timerArrived=prev and prev.ends==0 and finish>0
            if not prev or not prev.ends or timerArrived or refreshed then
                local observed=prev and prev.observed
                -- A zero expiry identifies the buff but proves nothing
                -- about when it was applied. Keep the last reliable sample.
                local fresh={ends=finish,warned=due,observed=finish>0 and now or observed}
                state[key]=fresh
                -- A real gain or refresh must have started after we last
                -- observed this family. Arrival order is not a cast time.
                if observed and started and started>=observed then
                    -- Keep the new timer even on a silent city refresh. Use
                    -- the application time, not the delayed scan time.
                    if not refreshed or not buff.refreshBelow or prev.ends-started<buff.refreshBelow then
                        enqueue(key,"gain",fresh)
                    end
                end
            else
                prev.missingAt=nil
                if finish>0 then prev.ends,prev.observed=finish,now end
                if due and not prev.warned then
                    prev.warned=true
                    -- Only announce a deadline we observed while it was
                    -- still in the future. Loading or correcting an already
                    -- short timer must not count as crossing that deadline.
                    if prev.warnAt and now>=prev.warnAt then enqueue(key,"warn",prev) end
                end
            end
            if finish>0 then
                local entry=state[key]
                entry.warnAt=not entry.warned and finish-threshold or nil
                local wait=(entry.warnAt or finish)-now
                if wait>0 then delay=math.min(delay or wait,wait) end
            end
        elseif not scan.unknown then
            if prev and prev.ends and (prev.ends==0 or prev.ends>now) then
                -- Aura snapshots may be incomplete during a map transition.
                -- Confirm a loss before treating the next sighting as new.
                prev.missingAt=prev.missingAt or now
                local wait=prev.missingAt+1.2-now
                if wait>0 then delay=math.min(delay or wait,wait)
                else state[key]={observed=prev.missingAt} end
            elseif not prev or prev.ends then state[key]={observed=now}
            else prev.observed=now end
        end
    end
    pump()
    return delay
end

-- The voice page reuses the Buff Manager's cards, switches and dropdowns.
local UI=G.UI
local controls={}
local function spellIcon(buff)
    local id=buff.ids[1]
    return (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id))
        or (GetSpellTexture and GetSpellTexture(id)) or 134400
end
function V.BuildSettings(parent,label,button,protect)
    local f=CreateFrame("Frame",nil,parent)
    f:SetPoint("TOPLEFT",0,-48)
    f:SetPoint("BOTTOMRIGHT")
    V.panel,f.controls=f,controls
    local c=controls
    local left=UI.MakeGlassCard(f)
    left:SetPoint("TOPLEFT");left:SetPoint("BOTTOMLEFT");left:SetWidth(306)
    UI.MakeSectionTitle(left,16,-14,"语音设置")
    label(left,16,48,13,"练级世界增益播报")
    c.enabled=UI.MakeSwitch(left,protect(function(on)
        V.Config().enabled=on
        B.ApplyEnabled()
    end))
    c.enabled:SetPoint("TOPRIGHT",-17,-46)
    label(left,16,86,12,"选择音色",true)
    for i,v in ipairs(V.voices) do
        local y=109+(i-1)*37
        c[v.key]=button(left,16,y,194,v.name.."  ·  "..v.style,protect(function()
            V.Config().voice=v.key
        end))
        button(left,219,y,71,"试听",function() V.Preview(v.key,"dragon_gain") end)
    end
    local function select(key,y,name,entries)
        label(left,16,y+6,13,name)
        c[key]=UI.AddChevron(button(left,139,y,151,"",function(self)
            local options={}
            for _,e in ipairs(entries) do
                options[#options+1]={text=e[2],checked=c[key].current==e[1],onClick=protect(function()
                    V.Config()[key]=e[1]
                    if key=="minutes" then B.Invalidate() end
                end)}
            end
            UI.ShowDropdown(self,options,164,"TOPLEFT")
        end))
    end
    local times={}
    for _,n in ipairs({1,2,3,5,10,15,20,30}) do times[#times+1]={n,"提前 "..n.." 分钟"} end
    select("minutes",270,"临期提醒",times)
    select("channel",307,"播放通道",{{"Master","主音量"},{"SFX","音效"}})
    label(left,16,363,12,"试听不改变所选音色。",true)
    label(left,16,389,12,"临期时间独立于睡袋和普通增益。",true)

    local right=UI.MakeGlassCard(f)
    right:SetPoint("TOPLEFT",left,"TOPRIGHT",10,0);right:SetPoint("BOTTOMRIGHT")
    UI.MakeSectionTitle(right,16,-14,"世界增益")
    label(right,18,52,12,"增益与剩余时间",true)
    local function heading(text,x)
        local title=label(right,0,52,12,text,true)
        title:ClearAllPoints();title:SetPoint("TOPRIGHT",x,-52)
    end
    heading("获得时",-232)
    heading("临期时",-86)
    for i,buff in ipairs(V.buffs) do
        local row=CreateFrame("Frame",nil,right)
        row:SetPoint("TOPLEFT",12,-76-(i-1)*74)
        row:SetPoint("TOPRIGHT",-12,-76-(i-1)*74)
        row:SetHeight(68)
        local bg=row:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.6,.76,.94,i%2==1 and .065 or .023)
        B.ListIcon(row):SetTexture(spellIcon(buff))
        label(row,51,13,14,buff.name)
        c[buff.key]=label(row,51,37,12,nil,true)
        for j,suffix in ipairs({"gain","warn"}) do
            local key=buff.key.."_"..suffix
            local offset=(2-j)*146
            local sw=UI.MakeSwitch(row,protect(function(on) V.Config()[key]=on end))
            sw:SetPoint("RIGHT",-98-offset,0)
            local sample=UI.MakeButton(row,68,25,"试听","subtle")
            sample:SetPoint("RIGHT",-18-offset,0)
            sample:SetScript("OnClick",function() V.Preview(V.Voice(),key) end)
            c[key]={switch=sw,sample=sample}
        end
    end
    UI.MakeSectionTitle(right,16,-316,"播报规则")
    label(right,18,350,12,"未满 60 级、处于练级模式时生效。进入团本后暂停。",true)
    label(right,18,376,12,"暴风城的力量首次获得时播报，刷新前剩余不足 45 分钟才再次播报。",true)
    label(right,18,402,12,"临期按最新到期时间提醒一次。登录或重载时不补报已有增益。",true)
end

function V.RefreshSettings()
    local c,cfg=controls,V.Config()
    c.enabled:SetChecked(V.Selected(),false)
    for _,v in ipairs(V.voices) do c[v.key]:SetKind(v.key==V.Voice() and "primary" or "subtle") end
    c.minutes.current=V.Minutes()
    c.minutes.label:SetText("提前 "..c.minutes.current.." 分钟")
    c.channel.current=cfg.channel=="SFX" and "SFX" or "Master"
    c.channel.label:SetText(c.channel.current=="SFX" and "音效" or "主音量")
    for _,buff in ipairs(V.buffs) do
        for _,suffix in ipairs({"gain","warn"}) do
            local key=buff.key.."_"..suffix
            c[key].switch:SetChecked(cfg[key]~=false,false)
        end
        local entry=state[buff.key]
        local t=entry and entry.ends
        local status="未获得"
        if not V.Eligible() then status="未监控"
        elseif not entry then status="等待数据"
        elseif t==0 then status="已生效"
        elseif t and t>GetTime() then status="剩余 "..B.Time(t-GetTime()) end
        c[buff.key]:SetText(buff.short.."  ·  "..status)
    end
end
