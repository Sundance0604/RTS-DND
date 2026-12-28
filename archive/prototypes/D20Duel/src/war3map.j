// D20 Duel | one player, two ordinary hfoo units. Classic JASS for TFT 1.30.4.
globals
    unit array fighter
    integer array modStr
    integer array ac
    integer array swings
    integer array hits
    integer array wins
    string array color
    string array side
    multiboard panel = null
    trigger combat = null
    timer phaseClock = null
    integer bout = 0
    boolean live = false
    boolean autoNext = true
    constant integer LIFE_CAP = 50
    constant integer PROF = 2
    constant real INTERVAL = 1.35
    constant string GOLD = "|cffffd580"
endglobals

function Cell takes integer row, integer col, string value returns nothing
    local multiboarditem itemSlot = MultiboardGetItem(panel,row,col)
    call MultiboardSetItemValue(itemSlot,value)
    call MultiboardReleaseItem(itemSlot)
    set itemSlot = null
endfunction

function Heading takes string phase returns nothing
    call MultiboardSetTitleText(panel,GOLD+"D20   /   第 "+I2S(bout)+" 局|r     "+phase)
endfunction

function MakePanel takes nothing returns nothing
    local integer r = 0
    local integer c
    local multiboarditem it
    set panel = CreateMultiboard()
    call MultiboardSetColumnCount(panel,3)
    call MultiboardSetRowCount(panel,8)
    loop
        exitwhen r >= 8
        set c = 0
        loop
            exitwhen c >= 3
            set it = MultiboardGetItem(panel,r,c)
            call MultiboardSetItemStyle(it,true,false)
            if c == 0 then
                call MultiboardSetItemWidth(it,0.055)
            else
                call MultiboardSetItemWidth(it,0.085)
            endif
            call MultiboardReleaseItem(it)
            set c = c+1
        endloop
        set r = r+1
    endloop
    set it = null
    call Cell(0,0,GOLD+"步兵|r")
    call Cell(1,0,"生命")
    call Cell(2,0,"护甲")
    call Cell(3,0,"伤害")
    call Cell(4,0,"命中骰")
    call Cell(5,0,"结果")
    call Cell(6,0,"中 / 攻")
    call Cell(7,0,GOLD+"胜场|r")
    call MultiboardDisplay(panel,true)
    call MultiboardMinimize(panel,false)
endfunction

function Pop takes integer victim, string msg returns nothing
    local texttag tag = CreateTextTag()
    local real x = GetUnitX(fighter[victim])
    local real vx = 0.024
    if victim == 0 then
        set x = x-120.0
        set vx = -vx
    else
        set x = x+35.0
    endif
    call SetTextTagText(tag,msg,0.027)
    call SetTextTagPos(tag,x,GetUnitY(fighter[victim]),132.0)
    call SetTextTagColor(tag,255,255,255,255)
    call SetTextTagVelocity(tag,vx,0.040)
    call SetTextTagPermanent(tag,false)
    call SetTextTagLifespan(tag,1.12)
    call SetTextTagFadepoint(tag,0.72)
    call SetTextTagVisibility(tag,true)
    set tag = null
endfunction

// All damage in this closed scenario comes from the two native melee attacks.
// Substitute exactly once, after engine mitigation. Never call UnitDamageTarget here.
function ResolveSwing takes nothing returns nothing
    local integer a = 0
    local integer b
    local integer roll
    local integer bonus
    local integer d1 = 0
    local integer d2 = 0
    local integer dmg = 0
    local string result
    local string dice
    if not live then
        call BlzSetEventDamage(0.0)
        return
    endif
    if GetEventDamageSource() == fighter[1] then
        set a = 1
    endif
    set b = 1-a
    if GetEventDamageSource() != fighter[a] or GetTriggerUnit() != fighter[b] then
        call BlzSetEventDamage(0.0)
        return
    endif
    set roll = GetRandomInt(1,20)
    set bonus = modStr[a]+PROF
    set swings[a] = swings[a]+1
    set dice = I2S(roll)+"+"+I2S(bonus)+"="+I2S(roll+bonus)
    if roll == 20 or (roll != 1 and roll+bonus >= ac[b]) then
        set d1 = GetRandomInt(1,8)
        set hits[a] = hits[a]+1
        if roll == 20 then
            set d2 = GetRandomInt(1,8)
        endif
        set dmg = d1+d2+modStr[a]
    endif
    call BlzSetEventDamage(I2R(dmg))
    if roll == 20 then
        set result = GOLD+"暴击 "+I2S(dmg)+"|r"
        call Pop(b,GOLD+"暴击  -"+I2S(dmg)+"|r")
    elseif dmg > 0 then
        set result = "|cff9be6aa命中 "+I2S(dmg)+"|r"
        call Pop(b,"|cffffe3b5-"+I2S(dmg)+"|r")
    else
        set result = "|cffb5bed0未命中|r"
        call Pop(b,result)
    endif
    call Cell(4,a+1,dice)
    call Cell(5,a+1,result)
    call Cell(6,a+1,I2S(hits[a])+" / "+I2S(swings[a]))
    if dmg > 0 then
        set result = result+"   ("+I2S(d1)
        if roll == 20 then
            set result = result+"+"+I2S(d2)
        endif
        set result = result+"+"+I2S(modStr[a])+")"
    endif
    call DisplayTimedTextToPlayer(Player(0),0.,0.,2.35,color[a]+side[a]+"|r   D20  "+dice+"   vs   AC "+I2S(ac[b])+"     "+result)
endfunction

function ShowLife takes nothing returns nothing
    local integer i = 0
    local integer hp
    loop
        exitwhen i == 2
        set hp = R2I(GetWidgetLife(fighter[i])+0.5)
        if hp < 0 then
            set hp = 0
        endif
        call Cell(1,i+1,color[i]+I2S(hp)+" / "+I2S(LIFE_CAP)+"|r")
        set i = i+1
    endloop
endfunction

function Recenter takes nothing returns nothing
    call SetCameraPosition(0.,0.)
    call SetCameraField(CAMERA_FIELD_TARGET_DISTANCE,1030.,0.)
    call SetCameraField(CAMERA_FIELD_ANGLE_OF_ATTACK,316.,0.)
    call SetCameraField(CAMERA_FIELD_ROTATION,90.,0.)
endfunction

function StartFight takes nothing returns nothing
    set live = true
    call Heading("交锋中")
    call IssueTargetOrder(fighter[0],"attack",fighter[1])
    call IssueTargetOrder(fighter[1],"attack",fighter[0])
endfunction

function Spawn takes integer i, real x, real facing returns nothing
    local unit u = CreateUnit(Player(i),'hfoo',x,0.,facing)
    set fighter[i] = u
    set swings[i] = 0
    set hits[i] = 0
    call SetUnitColor(u,ConvertPlayerColor(1-i))
    call SetUnitScale(u,1.23,1.23,1.23)
    call BlzSetUnitMaxHP(u,LIFE_CAP)
    call SetWidgetLife(u,I2R(LIFE_CAP))
    call BlzSetUnitArmor(u,0.)
    call BlzSetUnitBaseDamage(u,modStr[i],0)
    call BlzSetUnitDiceNumber(u,1,0)
    call BlzSetUnitDiceSides(u,8,0)
    call BlzSetUnitAttackCooldown(u,INTERVAL,0)
    call SetUnitAcquireRange(u,120.)
    call TriggerRegisterUnitEvent(combat,u,EVENT_UNIT_DAMAGED)
    call Cell(0,1+i,color[i]+side[i]+"|r")
    call Cell(2,1+i,"AC "+I2S(ac[i]))
    call Cell(3,1+i,"1d8+"+I2S(modStr[i]))
    call Cell(4,1+i,"+ "+I2S(PROF+modStr[i]))
    call Cell(5,1+i,"-")
    call Cell(6,1+i,"0 / 0")
    call Cell(7,1+i,GOLD+I2S(wins[i])+"|r")
    set u = null
endfunction

function NewBout takes nothing returns nothing
    set live = false
    call PauseTimer(phaseClock)
    if combat != null then
        call DestroyTrigger(combat)
        call RemoveUnit(fighter[0])
        call RemoveUnit(fighter[1])
    endif
    set combat = CreateTrigger()
    call TriggerAddAction(combat,function ResolveSwing)
    set bout = bout+1
    call Spawn(0,-280.,0.)
    call Spawn(1,280.,180.)
    call Recenter()
    call ClearSelection()
    call SelectUnit(fighter[0],true)
    call ShowLife()
    call Heading("准备")
    call ClearTextMessages()
    call DisplayTimedTextToPlayer(Player(0),0.,0.,3.1,GOLD+"双刃试炼|r    D20 + 命中加值 ≥ 对方 AC 即命中    /    自然 20 暴击")
    call DisplayTimedTextToPlayer(Player(0),0.,0.,3.1,"-r  重开     -auto  切换连战     -cam  镜头回中")
    call TimerStart(phaseClock,2.5,false,function StartFight)
endfunction

function OnDeath takes nothing returns nothing
    local integer win = 0
    if not live then
        return
    endif
    if GetTriggerUnit() == fighter[0] then
        set win = 1
    elseif GetTriggerUnit() != fighter[1] then
        return
    endif
    set live = false
    set wins[win] = wins[win]+1
    call Cell(7,win+1,GOLD+I2S(wins[win])+"|r")
    call Heading(color[win]+side[win]+"胜出|r")
    call DisplayTimedTextToPlayer(Player(0),0.,0.,6.0,color[win]+side[win]+"获胜|r     剩余生命  "+I2S(R2I(GetWidgetLife(fighter[win])+0.5))+"     命中  "+I2S(hits[win])+" / "+I2S(swings[win]))
    if autoNext then
        call DisplayTimedTextToPlayer(Player(0),0.,0.,6.,GOLD+"8 秒后下一局|r     -auto  暂停连战     -r  立即重开")
        call TimerStart(phaseClock,8.,false,function NewBout)
    else
        call DisplayTimedTextToPlayer(Player(0),0.,0.,6.,"-r  再来一局")
    endif
endfunction

function Chat takes nothing returns nothing
    local string cmd = GetEventPlayerChatString()
    if cmd == "-r" then
        call NewBout()
    elseif cmd == "-cam" then
        call Recenter()
    elseif cmd == "-auto" then
        set autoNext = not autoNext
        if autoNext then
            call DisplayTimedTextToPlayer(Player(0),0.,0.,2.,"已开启自动连战")
            if not live and (GetWidgetLife(fighter[0]) < 0.405 or GetWidgetLife(fighter[1]) < 0.405) then
                call TimerStart(phaseClock,2.,false,function NewBout)
            endif
        else
            if not live and (GetWidgetLife(fighter[0]) < 0.405 or GetWidgetLife(fighter[1]) < 0.405) then
                call PauseTimer(phaseClock)
            endif
            call DisplayTimedTextToPlayer(Player(0),0.,0.,2.,"已关闭自动连战，本局结束后保留战报")
        endif
    endif
endfunction

function Setup takes nothing returns nothing
    local trigger deaths = CreateTrigger()
    local trigger chat = CreateTrigger()
    local integer i = 0
    local real angle
    local real radius
    set phaseClock = CreateTimer()
    set color[0] = "|cff74c8ff"
    set color[1] = "|cffff8270"
    set side[0] = "蓝方"
    set side[1] = "红方"
    set modStr[0] = 3
    set modStr[1] = 2
    set ac[0] = 16
    set ac[1] = 18
    call TriggerRegisterPlayerUnitEvent(deaths,Player(0),EVENT_PLAYER_UNIT_DEATH,null)
    call TriggerRegisterPlayerUnitEvent(deaths,Player(1),EVENT_PLAYER_UNIT_DEATH,null)
    call TriggerAddAction(deaths,function OnDeath)
    call TriggerRegisterPlayerChatEvent(chat,Player(0),"-r",true)
    call TriggerRegisterPlayerChatEvent(chat,Player(0),"-cam",true)
    call TriggerRegisterPlayerChatEvent(chat,Player(0),"-auto",true)
    call TriggerAddAction(chat,function Chat)
    call FogMaskEnable(false)
    call FogEnable(false)
    call SetFloatGameState(GAME_STATE_TIME_OF_DAY,14.)
    call SuspendTimeOfDay(true)
    loop
        exitwhen i >= 56
        set angle = 6.2831853*I2R(i)/56.
        set radius = 876.+I2R(ModuloInteger(i*79,260))
        call CreateDestructable('LTlt',Cos(angle)*radius,Sin(angle)*radius,0.,0.85+0.08*I2R(ModuloInteger(i,5)),ModuloInteger(i,3))
        set i = i+1
    endloop
    set i = 0
    loop
        exitwhen i >= 4
        set angle = 0.7853982+I2R(i)*1.5707963
        call AddSpecialEffect("Doodads\\Cinematic\\FireRockSmall\\FireRockSmall.mdl",Cos(angle)*510.,Sin(angle)*510.)
        set i = i+1
    endloop
    call MakePanel()
    call NewBout()
    call TimerStart(CreateTimer(),0.15,true,function ShowLife)
    set deaths = null
    set chat = null
endfunction

function main takes nothing returns nothing
    call SetCameraBounds(-1536.,-1280.,1536.,1280.,-1536.,1280.,1536.,-1280.)
    call SetDayNightModels("Environment\\DNC\\DNCLordaeron\\DNCLordaeronTerrain\\DNCLordaeronTerrain.mdl","Environment\\DNC\\DNCLordaeron\\DNCLordaeronUnit\\DNCLordaeronUnit.mdl")
    call NewSoundEnvironment("Default")
    call SetAmbientDaySound("LordaeronSummerDay")
    call SetAmbientNightSound("LordaeronSummerNight")
    call InitBlizzard()
    call TimerStart(CreateTimer(),0.1,false,function Setup)
endfunction

function config takes nothing returns nothing
    call SetMapName("D20  |  双刃试炼")
    call SetMapDescription("步兵决斗  /  D20 对抗护甲等级")
    call SetPlayers(2)
    call SetTeams(2)
    call SetGamePlacement(MAP_PLACEMENT_TEAMS_TOGETHER)
    call DefineStartLocation(0,-280.,0.)
    call DefineStartLocation(1,280.,0.)
    call SetPlayerStartLocation(Player(0),0)
    call ForcePlayerStartLocation(Player(0),0)
    call SetPlayerTeam(Player(0),0)
    call SetPlayerColor(Player(0),ConvertPlayerColor(1))
    call SetPlayerRacePreference(Player(0),RACE_PREF_HUMAN)
    call SetPlayerRaceSelectable(Player(0),false)
    call SetPlayerController(Player(0),MAP_CONTROL_USER)
    call SetPlayerStartLocation(Player(1),1)
    call ForcePlayerStartLocation(Player(1),1)
    call SetPlayerTeam(Player(1),1)
    call SetPlayerColor(Player(1),ConvertPlayerColor(0))
    call SetPlayerRacePreference(Player(1),RACE_PREF_HUMAN)
    call SetPlayerRaceSelectable(Player(1),false)
    call SetPlayerController(Player(1),MAP_CONTROL_COMPUTER)
endfunction
