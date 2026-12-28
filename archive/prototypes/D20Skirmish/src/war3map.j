// D20 Skirmish. Single-player Warcraft III 1.30.4, classic JASS.
// Slots 1..3 are blue, 4..6 red. Zero means no target.
globals
    unit array fighter
    integer array role
    integer array model
    string array job
    string array shortName
    string array color
    integer array maxLife
    integer array hp
    integer array ac
    integer array bonus
    integer array power
    real array interval
    integer array focus
    integer array plan
    integer array cooldown
    lightning array beam
    integer array flash
    integer array pendingFrom
    integer array pendingTo
    integer pending = 0
    integer caster = 0
    integer bout = 0
    integer blueWins = 0
    integer redWins = 0
    constant integer READY = 0
    constant integer FIGHT = 1
    constant integer OVER = 2
    integer phase = 0
    integer remaining = 0
    boolean frozen = false
    boolean autoNext = true
    multiboard panel = null
    trigger combat = null
    constant string GOLD = "|cffffd580"
    constant string CYAN = "|cff8aeafa"
endglobals

function Note takes string msg returns nothing
    call DisplayTimedTextToPlayer(Player(0),0.,0.,4.,msg)
endfunction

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
    call MultiboardSetColumnCount(panel,5)
    call MultiboardSetRowCount(panel,9)
    loop
        exitwhen r >= 9
        set c = 0
        loop
            exitwhen c >= 5
            set it = MultiboardGetItem(panel,r,c)
            call MultiboardSetItemStyle(it,true,false)
            if c == 3 then
                call MultiboardSetItemWidth(it,0.093)
            elseif c == 2 then
                call MultiboardSetItemWidth(it,0.032)
            elseif c == 1 then
                call MultiboardSetItemWidth(it,0.054)
            else
                call MultiboardSetItemWidth(it,0.058)
            endif
            call MultiboardReleaseItem(it)
            set c = c+1
        endloop
        set r = r+1
    endloop
    set it = null
    call Cell(0,0,GOLD+"角色|r")
    call Cell(0,1,"生命")
    call Cell(0,2,"AC")
    call Cell(0,3,"骰+值 / AC")
    call Cell(0,4,"结果")
    call MultiboardDisplay(panel,true)
    call MultiboardMinimize(panel,false)
endfunction

function Pop takes integer victim, string msg returns nothing
    local texttag tag = CreateTextTag()
    local real x = GetUnitX(fighter[victim])
    local real vx = 0.024
    if victim <= 3 then
        set x = x-120.0
        set vx = -vx
    else
        set x = x+35.0
    endif
    call SetTextTagText(tag,msg,0.023)
    call SetTextTagPos(tag,x,GetUnitY(fighter[victim]),165.0)
    call SetTextTagColor(tag,255,255,255,255)
    call SetTextTagVelocity(tag,vx,0.040)
    call SetTextTagPermanent(tag,false)
    call SetTextTagLifespan(tag,1.12)
    call SetTextTagFadepoint(tag,0.72)
    call SetTextTagVisibility(tag,true)
    set tag = null
endfunction

function Recenter takes nothing returns nothing
    call SetCameraPosition(0.,0.)
    call SetCameraField(CAMERA_FIELD_TARGET_DISTANCE,1550.,0.)
    call SetCameraField(CAMERA_FIELD_ANGLE_OF_ATTACK,308.,0.)
    call SetCameraField(CAMERA_FIELD_ROTATION,90.,0.)
endfunction

function SlotOf takes unit u returns integer
    local integer i = 1
    loop
        exitwhen i > 6
        if fighter[i] == u then
            return i
        endif
        set i = i+1
    endloop
    return 0
endfunction

function Enemies takes integer a, integer b returns boolean
    return hp[a] > 0 and hp[b] > 0 and ((a <= 3 and b > 3) or (a > 3 and b <= 3))
endfunction

function DistanceSq takes integer a, integer b returns real
    local real dx = GetUnitX(fighter[a])-GetUnitX(fighter[b])
    local real dy = GetUnitY(fighter[a])-GetUnitY(fighter[b])
    return dx*dx+dy*dy
endfunction

function Nearest takes integer a returns integer
    local integer b = 1
    local integer best = 0
    local real dist = 99999999.
    loop
        exitwhen b > 6
        if Enemies(a,b) and DistanceSq(a,b) < dist then
            set dist = DistanceSq(a,b)
            set best = b
        endif
        set b = b+1
    endloop
    return best
endfunction

function Attack takes integer a, integer b returns nothing
    if Enemies(a,b) then
        set focus[a] = b
        call IssueTargetOrder(fighter[a],"attack",fighter[b])
    endif
endfunction

function OnAttack takes nothing returns nothing
    local integer a = SlotOf(GetAttacker())
    local integer b = SlotOf(GetTriggerUnit())
    if Enemies(a,b) then
        set focus[a] = b
    endif
endfunction

// Follow explicit focus changes immediately, before the next attack wind-up.
function MageOrder takes nothing returns nothing
    local integer a = SlotOf(GetTriggerUnit())
    local integer b
    if a != 2 or phase != FIGHT or frozen then
        return
    endif
    set b = SlotOf(GetOrderTargetUnit())
    if Enemies(a,b) then
        set focus[a] = b
    else
        set focus[a] = 0
    endif
endfunction

function SpellRow takes integer a returns integer
    if a == 2 then
        return 7
    endif
    return 8
endfunction

function ShowCooldown takes integer a returns nothing
    local integer row = SpellRow(a)
    if hp[a] <= 0 then
        call Cell(row,1,"--")
    elseif cooldown[a] > 0 then
        call Cell(row,1,I2S((cooldown[a]+9)/10)+"秒")
    else
        call Cell(row,1,CYAN+"就绪|r")
    endif
endfunction

function ShowLife takes integer a returns nothing
    if hp[a] <= 0 then
        call Cell(a,1,"|cff989898倒下|r")
        if role[a] == 2 then
            call ShowCooldown(a)
        endif
    else
        call Cell(a,1,color[a]+I2S(hp[a])+"/"+I2S(maxLife[role[a]])+"|r")
    endif
endfunction

// No nested damage here. Native attacks, delayed impacts and lightning all roll once.
function ResolveHit takes nothing returns nothing
    local integer a = SlotOf(GetEventDamageSource())
    local integer b = SlotOf(GetTriggerUnit())
    local integer row = a
    local integer roll
    local integer modifier = bonus[role[a]]
    local integer dmg = power[role[a]]
    local integer armor = ac[role[b]]
    local string prefix = ""
    local string result
    if phase != FIGHT or not Enemies(a,b) then
        call BlzSetEventDamage(0.)
        return
    endif
    if frozen then
        // A stock ranged missile can arrive even after PauseUnit.
        set pending = pending+1
        set pendingFrom[pending] = a
        set pendingTo[pending] = b
        call BlzSetEventDamage(0.)
        return
    endif
    if caster == a then
        set row = SpellRow(a)
        set prefix = CYAN+"雷击 |r"
        set modifier = 7
        set dmg = 14
    endif
    set roll = GetRandomInt(1,20)
    if roll+modifier < armor then
        set dmg = 0
        set result = "|cffadb5c6未中|r"
    else
        set result = GOLD+"-"+I2S(dmg)+"|r"
    endif
    // Ignore any fractional STR regeneration when determining a killing hit.
    call SetWidgetLife(fighter[b],I2R(hp[b]))
    call BlzSetEventDamage(I2R(dmg))
    set hp[b] = hp[b]-dmg
    if hp[b] < 0 then
        set hp[b] = 0
    endif
    call ShowLife(b)
    call Cell(row,3,I2S(roll)+"+"+I2S(modifier)+" / "+I2S(armor))
    call Cell(row,4,result)
    call Pop(b,prefix+result)
endfunction

function ClearBeam takes integer i returns nothing
    if beam[i] != null then
        call DestroyLightning(beam[i])
        set beam[i] = null
    endif
    set flash[i] = 0
endfunction

function MageTick takes integer a returns nothing
    local integer b = focus[a]
    if hp[a] <= 0 then
        return
    endif
    if cooldown[a] > 0 then
        set cooldown[a] = cooldown[a]-1
        if ModuloInteger(cooldown[a],10) == 0 then
            call ShowCooldown(a)
        endif
    endif
    if cooldown[a] == 0 and Enemies(a,b) and DistanceSq(a,b) <= 650.*650. then
        set cooldown[a] = 50
        call ShowCooldown(a)
        set beam[a] = AddLightningEx("CLPB",true,GetUnitX(fighter[a]),GetUnitY(fighter[a]),100.,GetUnitX(fighter[b]),GetUnitY(fighter[b]),70.)
        set flash[a] = 3
        set caster = a
        call UnitDamageTarget(fighter[a],fighter[b],1.,false,false,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_MAGIC,WEAPON_TYPE_WHOKNOWS)
        set caster = 0
    endif
endfunction

function SetStopped takes boolean value returns nothing
    local integer i = 1
    loop
        exitwhen i > 6
        if hp[i] > 0 then
            call PauseUnit(fighter[i],value)
            if value then
                call SetUnitTimeScale(fighter[i],0.)
            else
                call SetUnitTimeScale(fighter[i],1.)
            endif
        endif
        set i = i+1
    endloop
endfunction

function Spawn takes integer i, integer kind, real x, real y returns nothing
    local integer team = 0
    local unit u
    if i > 3 then
        set team = 1
        set x = -x
        set color[i] = "|cffff8270"
    else
        set color[i] = "|cff74c8ff"
    endif
    set u = CreateUnit(Player(team),model[kind],x,y,180.*I2R(team))
    set fighter[i] = u
    set role[i] = kind
    set focus[i] = 0
    set plan[i] = 0
    set hp[i] = maxLife[kind]
    call SetUnitColor(u,ConvertPlayerColor(1-team))
    call SuspendHeroXP(u,true)
    call UnitModifySkillPoints(u,-GetHeroSkillPoints(u))
    call BlzSetUnitMaxHP(u,hp[i])
    call SetWidgetLife(u,I2R(hp[i]))
    call BlzSetUnitArmor(u,0.)
    call BlzSetUnitAttackCooldown(u,interval[kind],0)
    call SetUnitAcquireRange(u,850.)
    call TriggerRegisterUnitEvent(combat,u,EVENT_UNIT_DAMAGED)
    call Cell(i,0,color[i]+job[kind]+"|r")
    call ShowLife(i)
    call Cell(i,2,I2S(ac[kind]))
    call Cell(i,3,"+"+I2S(bonus[kind]))
    call Cell(i,4,"--")
    if kind == 2 then
        set cooldown[i] = 25
        call Cell(SpellRow(i),0,color[i]+"雷击|r")
        call Cell(SpellRow(i),3,"+7")
        call Cell(SpellRow(i),4,"--")
        call ShowCooldown(i)
    endif
    set u = null
endfunction

function NewBout takes nothing returns nothing
    local integer i = 1
    set phase = READY
    set remaining = 30
    set frozen = false
    set pending = 0
    set caster = 0
    call ClearSelection()
    if combat != null then
        call DestroyTrigger(combat)
        loop
            exitwhen i > 6
            call ClearBeam(i)
            call RemoveUnit(fighter[i])
            set fighter[i] = null
            set i = i+1
        endloop
    endif
    set combat = CreateTrigger()
    call TriggerAddAction(combat,function ResolveHit)
    set bout = bout+1
    call Spawn(1,1,-235.,0.)
    call Spawn(2,2,-470.,165.)
    call Spawn(3,3,-320.,-205.)
    call Spawn(4,1,-235.,0.)
    call Spawn(5,2,-470.,165.)
    call Spawn(6,3,-320.,-205.)
    call SetStopped(true)
    call Recenter()
    call SelectUnit(fighter[1],true)
    call SelectUnit(fighter[2],true)
    call SelectUnit(fighter[3],true)
    call Heading("准备 3 秒  /  Esc 暂停")
    call ClearTextMessages()
    call Note(GOLD+"蓝队  |r战士、法师、盗贼     D20 + 加值 ≥ 目标 AC 即命中     法师自动雷击")
    call Note("Esc 或 -p 暂停 / 继续     -r 重开     -cam 镜头回中     -auto 切换连战")
endfunction

function GiveOrders takes boolean opening returns nothing
    local integer i = 1
    loop
        exitwhen i > 6
        if Enemies(i,plan[i]) then
            call Attack(i,plan[i])
        elseif opening then
            call Attack(i,Nearest(i))
        endif
        if plan[i] != 0 then
            call Cell(i,0,color[i]+job[role[i]]+"|r")
        endif
        set plan[i] = 0
        set i = i+1
    endloop
endfunction

function ChooseTarget takes integer b returns nothing
    local integer i = 1
    local integer n = 0
    if phase == OVER or hp[b] <= 0 then
        call Note("该目标已倒下或本局已经结束。")
        return
    endif
    loop
        exitwhen i > 3
        if hp[i] > 0 and IsUnitSelected(fighter[i],Player(0)) then
            if frozen or phase == READY then
                set plan[i] = b
                call Cell(i,0,color[i]+shortName[role[i]]+"|r>"+color[b]+shortName[role[b]]+"|r")
            else
                call Attack(i,b)
            endif
            set n = n+1
        endif
        set i = i+1
    endloop
    if n == 0 then
        call Note("请先选中一名或多名蓝方队员。")
    else
        call Note(GOLD+I2S(n)+" 名队员|r  攻击目标  "+color[b]+job[role[b]]+"|r")
    endif
endfunction

function TogglePause takes nothing returns nothing
    local integer i = 1
    local integer a
    local integer b
    set frozen = not frozen
    if frozen then
        if phase == FIGHT then
            call SetStopped(true)
        endif
        call Heading(GOLD+"已暂停  /  Esc 继续|r")
        call ClearTextMessages()
        if phase == OVER then
            call Note("已暂停连战。Esc 继续，-r 立即重开。")
        else
            call Note(GOLD+"已暂停|r    选中蓝方队员，输入  -1 战士   -2 法师   -3 盗贼  指定敌人")
            call Note("可分组指定，恢复战斗后执行。Esc 或 -p 继续。")
        endif
    elseif phase == FIGHT then
        call Heading("交锋中  /  Esc 暂停")
        call SetStopped(false)
        // Replay impacts in arrival order outside EVENT_UNIT_DAMAGED.
        loop
            exitwhen i > pending
            set a = pendingFrom[i]
            set b = pendingTo[i]
            if Enemies(a,b) then
                call UnitDamageTarget(fighter[a],fighter[b],1.,true,true,ATTACK_TYPE_NORMAL,DAMAGE_TYPE_NORMAL,WEAPON_TYPE_WHOKNOWS)
            endif
            set i = i+1
        endloop
        set pending = 0
        call GiveOrders(false)
        call Note("战斗继续")
    elseif phase == READY then
        call Heading("准备  /  Esc 暂停")
        call Note("倒计时继续，开战时执行指令。")
    else
        call Heading("战报  /  -r 重开")
    endif
endfunction

function Finish takes integer winner returns nothing
    local string msg
    set phase = OVER
    set remaining = 80
    call SetStopped(true)
    if winner == 1 then
        set blueWins = blueWins+1
        set msg = color[1]+"蓝队胜|r"
    else
        set redWins = redWins+1
        set msg = color[4]+"红队胜|r"
    endif
    set msg = msg+"    "+color[1]+I2S(blueWins)+"|r  /  "+color[4]+I2S(redWins)+"|r"
    call Heading(msg)
    if autoNext then
        call Note(msg+"    8 秒后重开    -auto 保留战报")
    else
        call Note(msg+"    -r 再来一局")
    endif
endfunction

// One shared clock for preparation, cooldowns, combat and the next round.
function Tick takes nothing returns nothing
    local integer i = 1
    if frozen then
        return
    endif
    loop
        exitwhen i > 6
        if flash[i] > 0 then
            set flash[i] = flash[i]-1
            if flash[i] == 0 then
                call ClearBeam(i)
            endif
        endif
        set i = i+1
    endloop
    if phase == READY then
        set remaining = remaining-1
        if remaining == 0 then
            set phase = FIGHT
            call SetStopped(false)
            call GiveOrders(true)
            call Heading("交锋中  /  Esc 暂停")
        elseif ModuloInteger(remaining,10) == 0 then
            call Heading("准备 "+I2S(remaining/10)+" 秒  /  Esc 暂停")
        endif
    elseif phase == FIGHT then
        set i = 1
        loop
            exitwhen i > 6
            if hp[i] > 0 and GetUnitCurrentOrder(fighter[i]) == 0 and not Enemies(i,focus[i]) then
                call Attack(i,Nearest(i))
            endif
            set i = i+1
        endloop
        call MageTick(2)
        call MageTick(5)
        if hp[4]+hp[5]+hp[6] == 0 then
            call Finish(1)
        elseif hp[1]+hp[2]+hp[3] == 0 then
            call Finish(2)
        endif
    elseif autoNext then
        set remaining = remaining-1
        if remaining <= 0 then
            call NewBout()
        endif
    endif
endfunction

function Chat takes nothing returns nothing
    local string cmd = GetEventPlayerChatString()
    if cmd == "-p" then
        call TogglePause()
    elseif cmd == "-r" then
        call NewBout()
    elseif cmd == "-cam" then
        call Recenter()
    elseif cmd == "-1" or cmd == "-2" or cmd == "-3" then
        call ChooseTarget(3+S2I(SubString(cmd,1,2)))
    elseif cmd == "-auto" then
        set autoNext = not autoNext
        if autoNext then
            call Note("已开启自动连战")
        else
            call Note("已关闭自动连战，保留战报。输入 -r 开新局。")
        endif
    endif
endfunction

function Setup takes nothing returns nothing
    local trigger chat = CreateTrigger()
    local trigger esc = CreateTrigger()
    local trigger attacks = CreateTrigger()
    local trigger orders = CreateTrigger()
    local integer i = 0
    local real angle
    local real radius
    set model[1] = 'Hmkg'
    set job[1] = "战士"
    set shortName[1] = "战"
    set maxLife[1] = 96
    set ac[1] = 16
    set bonus[1] = 6
    set power[1] = 8
    set interval[1] = 1.60
    set model[2] = 'Hamg'
    set job[2] = "法师"
    set shortName[2] = "法"
    set maxLife[2] = 54
    set ac[2] = 12
    set bonus[2] = 5
    set power[2] = 5
    set interval[2] = 1.90
    set model[3] = 'Ewar'
    set job[3] = "盗贼"
    set shortName[3] = "贼"
    set maxLife[3] = 68
    set ac[3] = 14
    set bonus[3] = 7
    set power[3] = 7
    set interval[3] = 1.25
    call TriggerRegisterPlayerUnitEvent(attacks,Player(0),EVENT_PLAYER_UNIT_ATTACKED,null)
    call TriggerRegisterPlayerUnitEvent(attacks,Player(1),EVENT_PLAYER_UNIT_ATTACKED,null)
    call TriggerAddAction(attacks,function OnAttack)
    call TriggerRegisterPlayerUnitEvent(orders,Player(0),EVENT_PLAYER_UNIT_ISSUED_TARGET_ORDER,null)
    call TriggerRegisterPlayerUnitEvent(orders,Player(0),EVENT_PLAYER_UNIT_ISSUED_POINT_ORDER,null)
    call TriggerAddAction(orders,function MageOrder)
    call TriggerRegisterPlayerEvent(esc,Player(0),EVENT_PLAYER_END_CINEMATIC)
    call TriggerAddAction(esc,function TogglePause)
    call TriggerRegisterPlayerChatEvent(chat,Player(0),"-",false)
    call TriggerAddAction(chat,function Chat)
    call FogMaskEnable(false)
    call FogEnable(false)
    call SetFloatGameState(GAME_STATE_TIME_OF_DAY,14.)
    call SuspendTimeOfDay(true)
    loop
        exitwhen i >= 56
        set angle = 6.2831853*I2R(i)/56.
        set radius = 980.+I2R(ModuloInteger(i*79,260))
        call CreateDestructable('LTlt',Cos(angle)*radius,Sin(angle)*radius,0.,0.85+0.08*I2R(ModuloInteger(i,5)),ModuloInteger(i,3))
        set i = i+1
    endloop
    set i = 0
    loop
        exitwhen i >= 4
        set angle = 0.7853982+I2R(i)*1.5707963
        call AddSpecialEffect("Doodads\\Cinematic\\FireRockSmall\\FireRockSmall.mdl",Cos(angle)*680.,Sin(angle)*680.)
        set i = i+1
    endloop
    call MakePanel()
    call NewBout()
    call TimerStart(CreateTimer(),0.10,true,function Tick)
    set attacks = null
    set orders = null
    set esc = null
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
    call SetMapName("D20  |  三人小队")
    call SetMapDescription("3v3 战法贼  /  D20 对抗护甲等级")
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
