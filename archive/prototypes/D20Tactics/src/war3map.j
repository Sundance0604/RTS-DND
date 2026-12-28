// D20 Tactics for TFT 1.30.4. Heroes 1..6, water elementals 7/8.
// Channel only collects Warcraft orders. Damage, duration and cooldown use combat time.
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
    integer array stun
    integer array slow
    integer array lifetime
    effect array stars
    integer array spellCode
    integer array baseOrder
    integer array duration
    integer array cooldown
    // Custom point spells. sight holds the blue slot choosing a destination.
    integer sight = 0
    integer reselect = 0
    timer selectionClock = null
    real mouseX = 0.
    real mouseY = 0.
    real destX = 0.
    real destY = 0.
    boolean haveMouse = false
    boolean array approaching
    image castRing = null
    image impactRing = null
    lightning array tickMark
    real array rimX
    real array rimY
    string array label
    // Last persistent command, plus a flag indicating an explicit replacement in planning.
    integer array cmdId
    integer array cmdType
    integer array cmdUnit
    real array cmdX
    real array cmdY
    boolean array planned
    boolean array cancelOrder
    real array anchorX
    real array propAngle
    effect array hammer
    integer array aim
    real array hammerX
    real array hammerY
    real array anchorY
    boolean array halted
    boolean array locked
    boolean internal = false
    timer cancelTimer = null
    integer array pendingFrom
    integer array pendingTo
    integer pending = 0
    integer bout = 0
    integer blueWins = 0
    integer redWins = 0
    constant integer READY = 0
    constant integer FIGHT = 1
    constant integer OVER = 2
    integer phase = 0
    integer remaining = 0
    integer elapsed = 0
    boolean frozen = false
    boolean autoNext = true
    multiboard panel = null
    trigger combat = null
    constant string GOLD = "|cffffd580"
    constant string CYAN = "|cff8aeafa"
endglobals

function Blue takes integer i returns boolean
    return (i >= 1 and i <= 3) or i == 7
endfunction

function Planning takes nothing returns boolean
    return phase == READY or (phase == FIGHT and frozen)
endfunction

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
                call MultiboardSetItemWidth(it,0.088)
            elseif c == 2 then
                call MultiboardSetItemWidth(it,0.032)
            elseif c == 1 then
                call MultiboardSetItemWidth(it,0.054)
            else
                call MultiboardSetItemWidth(it,0.069)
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
    call Cell(0,3,"Q / W 秒")
    call Cell(0,4,"行动")
    call MultiboardDisplay(panel,true)
    call MultiboardMinimize(panel,false)
endfunction

function Pop takes integer victim, string msg returns nothing
    local texttag tag = CreateTextTag()
    local real x = GetUnitX(fighter[victim])
    local real vx = 0.024
    if Blue(victim) then
        set x = x-86.0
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
        exitwhen i > 8
        if u != null and fighter[i] == u then
            return i
        endif
        set i = i+1
    endloop
    return 0
endfunction

function Enemies takes integer a, integer b returns boolean
    return hp[a] > 0 and hp[b] > 0 and Blue(a) != Blue(b)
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
        exitwhen b > 8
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

function ReadyText takes integer ticks returns string
    if ticks <= 0 then
        return CYAN+"好|r"
    endif
    return I2S((ticks+9)/10)
endfunction

function ShowLife takes integer i returns nothing
    if hp[i] <= 0 then
        if i > 6 then
            call Cell(i,1,"--")
        else
            call Cell(i,1,"|cff989898倒下|r")
        endif
        call Cell(i,3,"--")
        call Cell(i,4,"--")
    else
        call Cell(i,1,color[i]+I2S(hp[i])+"/"+I2S(maxLife[role[i]])+"|r")
        if i <= 6 then
            call Cell(i,3,ReadyText(cooldown[2*i-1])+" / "+ReadyText(cooldown[2*i]))
        else
            call Cell(i,3,I2S((lifetime[i]+9)/10)+"秒")
        endif
    endif
endfunction

function AtPoint takes integer i, real x, real y, real radius returns boolean
    local real dx = GetUnitX(fighter[i])-x
    local real dy = GetUnitY(fighter[i])-y
    return dx*dx+dy*dy <= radius*radius
endfunction

function Status takes integer i, string msg returns nothing
    if hp[i] > 0 then
        call Cell(i,4,msg)
    endif
endfunction

function EffectAt takes string path, real x, real y returns nothing
    call DestroyEffect(AddSpecialEffect(path,x,y))
endfunction

// Keep the blue command card operable in planning. A paused enemy or stunned
// unit can use PauseUnit, but this native would lock player spell buttons.
function Lock takes integer i, boolean value returns nothing
    if locked[i] != value then
        set locked[i] = value
        call PauseUnit(fighter[i],value)
    endif
endfunction

function StopNow takes integer i returns nothing
    set internal = true
    call IssueImmediateOrder(fighter[i],"stop")
    set internal = false
endfunction

function CancelNative takes nothing returns nothing
    local integer i = 1
    loop
        exitwhen i > 8
        if cancelOrder[i] and hp[i] > 0 and Planning() then
            call StopNow(i)
        endif
        set cancelOrder[i] = false
        set i = i+1
    endloop
endfunction

// An order issued from inside its own order event can be overwritten by the
// engine. Cancel on the zero timer, before the next movement or attack step.
function DeferStop takes integer i returns nothing
    set cancelOrder[i] = true
    call TimerStart(cancelTimer,0.,false,function CancelNative)
endfunction

function SkillNumber takes integer a, integer id returns integer
    local integer q = 2*role[a]-1
    if a > 0 and a <= 6 and id != 0 then
        if id == baseOrder[q] or id == spellCode[q] then
            return q
        elseif id == baseOrder[q+1] or id == spellCode[q+1] then
            return q+1
        endif
    endif
    return 0
endfunction

function CoolIndex takes integer a, integer k returns integer
    if Blue(a) then
        return k
    endif
    return k+6
endfunction

// These are two independent overlays. Ground images show the full disc, and
// elevated lightning ticks outline the impact even if ground decals are hidden.
function Disc takes real radius, integer red, integer green, integer blue, integer alpha returns image
    local real size = radius*512./240.
    local image art = CreateImage("TacticsAim.tga",size,size,0.,0.,0.,0.,size*0.5,size*0.5,0.,2)
    if art != null and GetHandleId(art) != -1 then
        call SetImageColor(art,red,green,blue,alpha)
        call SetImageRenderAlways(art,true)
        call ShowImage(art,true)
        return art
    endif
    return null
endfunction

function CloseSight takes nothing returns nothing
    local integer i = 0
    if sight == 0 then
        return
    endif
    set sight = 0
    if castRing != null then
        call DestroyImage(castRing)
        set castRing = null
    endif
    if impactRing != null then
        call DestroyImage(impactRing)
        set impactRing = null
    endif
    loop
        exitwhen i >= 24
        if tickMark[i] != null then
            call DestroyLightning(tickMark[i])
            set tickMark[i] = null
        endif
        set i = i+1
    endloop
endfunction

function SetDestination takes integer a, real x, real y returns nothing
    local real ux = GetUnitX(fighter[a])
    local real uy = GetUnitY(fighter[a])
    local real dx = x-ux
    local real dy = y-uy
    local real distance = SquareRoot(dx*dx+dy*dy)
    if a == 3 and distance > 600. then
        set x = ux+dx*600./distance
        set y = uy+dy*600./distance
    endif
    set destX = x
    set destY = y
endfunction

function PaintSight takes nothing returns nothing
    local integer i = 0
    local real radius = 260.
    local real x1
    local real y1
    local real x2
    local real y2
    if sight == 0 then
        return
    endif
    if hp[sight] <= 0 or phase == OVER then
        call CloseSight()
        return
    endif
    if sight == 3 then
        set radius = 52.
    endif
    call SetDestination(sight,mouseX,mouseY)
    if castRing != null then
        call SetImagePosition(castRing,GetUnitX(fighter[sight]),GetUnitY(fighter[sight]),0.)
    endif
    if impactRing != null then
        call SetImagePosition(impactRing,destX,destY,0.)
    endif
    loop
        exitwhen i >= 24
        set x1 = destX+radius*rimX[i]
        set y1 = destY+radius*rimY[i]
        set x2 = destX+radius*rimX[i+1]
        set y2 = destY+radius*rimY[i+1]
        if tickMark[i] == null then
            set tickMark[i] = AddLightningEx("DRAL",false,x1,y1,18.,x2,y2,18.)
            if tickMark[i] != null then
                if sight == 2 then
                    call SetLightningColor(tickMark[i],0.36,0.86,1.,0.70)
                else
                    call SetLightningColor(tickMark[i],1.,0.72,0.26,0.85)
                endif
            endif
        else
            call MoveLightningEx(tickMark[i],false,x1,y1,18.,x2,y2,18.)
        endif
        set i = i+1
    endloop
endfunction

function OpenSight takes integer a returns nothing
    call CloseSight()
    set sight = a
    if not haveMouse then
        set mouseX = GetUnitX(fighter[a])
        set mouseY = GetUnitY(fighter[a])
    endif
    if a == 2 then
        set castRing = Disc(800.,136,210,255,112)
        set impactRing = Disc(260.,88,221,255,255)
        call Note(CYAN+"冰风暴  |r左键确认蓝圈，Esc 取消    射程 800 / 半径 260")
    else
        set castRing = Disc(600.,255,211,121,155)
        set impactRing = Disc(52.,255,210,89,255)
        call Note(GOLD+"闪烁  |r左键确认金圈，Esc 取消    最远 600")
    endif
    call PaintSight()
endfunction

function TrackMouse takes nothing returns nothing
    set mouseX = BlzGetTriggerPlayerMouseX()
    set mouseY = BlzGetTriggerPlayerMouseY()
    set haveMouse = true
endfunction

function ReturnSelection takes nothing returns nothing
    if hp[reselect] > 0 and phase != OVER then
        call ClearSelection()
        call SelectUnit(fighter[reselect],true)
    endif
    set reselect = 0
endfunction

function ConfirmSight takes nothing returns nothing
    local integer a = sight
    local integer k = 3
    if a == 0 then
        return
    endif
    if BlzGetTriggerPlayerMouseButton() != MOUSE_BUTTON_TYPE_LEFT then
        call CloseSight()
        return
    endif
    if a == 3 then
        set k = 6
    endif
    if hp[a] <= 0 or phase == OVER or cooldown[k] > 0 then
        call CloseSight()
        return
    endif
    call TrackMouse()
    call SetDestination(a,mouseX,mouseY)
    call CloseSight()
    // Store world coordinates, never an order against a clicked unit.
    set cmdX[a] = destX
    set cmdY[a] = destY
    set cmdUnit[a] = 0
    set cmdType[a] = 3
    set cmdId[a] = spellCode[k]
    set planned[a] = true
    set approaching[a] = false
    call Status(a,GOLD+label[k]+"|r")
    set reselect = a
    call TimerStart(selectionClock,0.03,false,function ReturnSelection)
endfunction

function Park takes integer i returns nothing
    local unit u = fighter[i]
    if cmdType[i] == 1 and cmdId[i] != 0 and SkillNumber(i,cmdId[i]) == 0 and (GetUnitCurrentOrder(u) == 0 or AtPoint(i,cmdX[i],cmdY[i],48.)) then
        set cmdId[i] = 0
    endif
    set anchorX[i] = GetUnitX(u)
    set anchorY[i] = GetUnitY(u)
    set halted[i] = true
    if Blue(i) then
        call Lock(i,false)
        set propAngle[i] = GetUnitPropWindow(u)
        call SetUnitPropWindow(u,0.)
        call SetUnitAcquireRange(u,0.)
        call StopNow(i)
    else
        call Lock(i,true)
    endif
    call SetUnitTimeScale(u,0.)
    set u = null
endfunction

function HoldPositions takes nothing returns nothing
    local integer i = 1
    if not Planning() then
        return
    endif
    loop
        exitwhen i > 8
        if Blue(i) and hp[i] > 0 and halted[i] then
            if not AtPoint(i,anchorX[i],anchorY[i],0.01) then
                call SetUnitX(fighter[i],anchorX[i])
                call SetUnitY(fighter[i],anchorY[i])
            endif
        endif
        set i = i+1
    endloop
endfunction

function OnAttack takes nothing returns nothing
    local integer a = SlotOf(GetAttacker())
    local integer b = SlotOf(GetTriggerUnit())
    if Planning() and Blue(a) then
        call DeferStop(a)
    elseif phase == FIGHT and Enemies(a,b) then
        set focus[a] = b
    endif
endfunction

function Remember takes nothing returns nothing
    local integer a = SlotOf(GetTriggerUnit())
    local integer id = GetIssuedOrderId()
    local integer k
    local integer b = 0
    local integer shape = 0
    local string desc
    if internal or not Blue(a) or hp[a] <= 0 or phase == OVER then
        return
    endif
    set k = SkillNumber(a,id)
    if k == 3 or k == 6 then
        if Planning() then
            call DeferStop(a)
        endif
        if cooldown[k] > 0 then
            call Note(label[k]+"还需 "+ReadyText(cooldown[k])+" 秒")
        else
            call OpenSight(a)
        endif
        return
    endif
    if GetTriggerEventId() == EVENT_PLAYER_UNIT_ISSUED_TARGET_ORDER then
        set b = SlotOf(GetOrderTargetUnit())
        if b == 0 then
            if Planning() then
                call DeferStop(a)
            endif
            return
        endif
        set shape = 2
        set desc = "跟随"
        if Enemies(a,b) then
            set desc = "攻"+shortName[role[b]]
        endif
    elseif GetTriggerEventId() == EVENT_PLAYER_UNIT_ISSUED_POINT_ORDER then
        set shape = 1
        set desc = "移动"
        if id == OrderId("attack") then
            set desc = "进攻"
        endif
    elseif id == OrderId("stop") then
        set desc = "停止"
    elseif id == OrderId("holdposition") then
        set desc = "坚守"
    elseif k == 0 then
        return
    endif
    if Planning() then
        call DeferStop(a)
    endif
    if k != 0 then
        if cooldown[k] > 0 then
            call Note(job[role[a]]+"的"+label[k]+"还需 "+ReadyText(cooldown[k])+" 秒")
            return
        endif
        set desc = label[k]
        if k == 1 and b > 0 then
            set desc = "锤"+shortName[role[b]]
        endif
    endif
    call CloseSight()
    set approaching[a] = false
    set cmdId[a] = id
    set cmdType[a] = shape
    set cmdUnit[a] = b
    if shape == 1 then
        set cmdX[a] = GetOrderPointX()
        set cmdY[a] = GetOrderPointY()
    endif
    if Planning() then
        set planned[a] = true
        call Status(a,GOLD+desc+"|r")
    else
        call Status(a,desc)
    endif
endfunction

function Replay takes integer i, boolean opening returns nothing
    local integer b = cmdUnit[i]
    local integer id = cmdId[i]
    local boolean ok = false
    if stun[i] > 0 then
        return
    endif
    if Blue(i) and cmdType[i] == 3 and id != 0 then
        // UnitTick executes this point spell after all units are released.
        set approaching[i] = false
        return
    endif
    if Blue(i) and id != 0 then
        set internal = true
        if cmdType[i] == 2 then
            if hp[b] > 0 then
                set ok = IssueTargetOrderById(fighter[i],id,fighter[b])
            endif
        elseif cmdType[i] == 1 then
            set ok = IssuePointOrderById(fighter[i],id,cmdX[i],cmdY[i])
        else
            set ok = IssueImmediateOrderById(fighter[i],id)
        endif
        set internal = false
        if not ok then
            set cmdId[i] = 0
        endif
    endif
    set planned[i] = false
    if not ok and (opening or Blue(i)) then
        if Enemies(i,focus[i]) then
            call Attack(i,focus[i])
        else
            call Attack(i,Nearest(i))
        endif
    endif
endfunction

// Only native basic attacks enter EVENT_UNIT_DAMAGED. A spell and a deferred
// missile use this same roll, then apply their result once outside the event.
function Strike takes integer a, integer b, integer k, integer damage, boolean nativeHit returns nothing
    local integer roll = GetRandomInt(1,20)
    local integer add = bonus[role[a]]
    local string msg = ""
    local boolean hit
    if k == 3 then
        set add = 7
    endif
    if k != 0 then
        set msg = CYAN+label[k]+" |r"
    endif
    set hit = roll+add >= ac[role[b]]
    if not hit then
        if k == 3 then
            set damage = damage/2
            set msg = msg+"半伤 "
        else
            set damage = 0
        endif
    endif
    if damage == 0 then
        set msg = msg+"|cffb8c1cf未中|r"
    else
        set msg = msg+GOLD+"-"+I2S(damage)+"|r"
    endif
    if not planned[a] then
        call Status(a,I2S(roll)+"+"+I2S(add)+"/"+I2S(ac[role[b]]))
    endif
    call Pop(b,msg)
    if nativeHit then
        call SetWidgetLife(fighter[b],I2R(hp[b]))
        call BlzSetEventDamage(I2R(damage))
    endif
    set hp[b] = hp[b]-damage
    if hp[b] < 0 then
        set hp[b] = 0
    endif
    if not nativeHit and damage > 0 then
        if hp[b] == 0 then
            call KillUnit(fighter[b])
        else
            call SetWidgetLife(fighter[b],I2R(hp[b]))
        endif
    endif
    if hp[b] == 0 then
        if stars[b] != null then
            call DestroyEffect(stars[b])
            set stars[b] = null
        endif
    elseif hit and k == 1 then
        set stun[b] = 15
        call Lock(b,true)
        if stars[b] == null then
            set stars[b] = AddSpecialEffectTarget("Abilities\\Spells\\Human\\Thunderclap\\ThunderclapTarget.mdl",fighter[b],"overhead")
        endif
        call Status(b,"眩晕")
    elseif hit and k == 2 then
        set slow[b] = 20
        call SetUnitMoveSpeed(fighter[b],GetUnitDefaultMoveSpeed(fighter[b])*0.5)
        call Status(b,"减速")
    endif
    call ShowLife(b)
endfunction

function ClearHammer takes integer a returns nothing
    if hammer[a] != null then
        call DestroyEffect(hammer[a])
        set hammer[a] = null
    endif
    set aim[a] = 0
endfunction

// One active hammer per warrior. Movement and impact use the same pause gate.
function FlyHammer takes integer a returns nothing
    local integer b = aim[a]
    local real dx
    local real dy
    local real d
    if b == 0 then
        return
    endif
    if hp[b] <= 0 then
        call ClearHammer(a)
        return
    endif
    set dx = GetUnitX(fighter[b])-hammerX[a]
    set dy = GetUnitY(fighter[b])-hammerY[a]
    set d = SquareRoot(dx*dx+dy*dy)
    if d <= 40. then
        call ClearHammer(a)
        call Strike(a,b,1,12,false)
    else
        set hammerX[a] = hammerX[a]+40.*dx/d
        set hammerY[a] = hammerY[a]+40.*dy/d
        if hammer[a] != null then
            call BlzSetSpecialEffectYaw(hammer[a],Atan2(dy,dx))
            call BlzSetSpecialEffectPosition(hammer[a],hammerX[a],hammerY[a],85.)
        endif
    endif
endfunction

function Motion takes nothing returns nothing
    call PaintSight()
    if Planning() then
        call HoldPositions()
    elseif phase == FIGHT then
        call FlyHammer(1)
        call FlyHammer(4)
    endif
endfunction

function ResolveHit takes nothing returns nothing
    local integer a = SlotOf(GetEventDamageSource())
    local integer b = SlotOf(GetTriggerUnit())
    // The visual Blizzard wave can send zero-damage events. Never roll them as auto attacks.
    if phase != FIGHT or GetEventDamage() <= 0. or not Enemies(a,b) then
        call BlzSetEventDamage(0.)
    elseif frozen then
        // Melee has no projectile. Only a mage or elemental can have a shot in flight.
        if (role[a] == 2 or role[a] == 4) and pending < 64 then
            set pending = pending+1
            set pendingFrom[pending] = a
            set pendingTo[pending] = b
        endif
        call BlzSetEventDamage(0.)
    else
        call Strike(a,b,0,power[role[a]],true)
    endif
endfunction

function RemoveActor takes integer i returns nothing
    call ClearHammer(i)
    if stars[i] != null then
        call DestroyEffect(stars[i])
        set stars[i] = null
    endif
    if fighter[i] != null then
        call RemoveUnit(fighter[i])
        set fighter[i] = null
    endif
    set hp[i] = 0
    set locked[i] = false
    set halted[i] = false
    set planned[i] = false
    set cmdType[i] = 0
    set approaching[i] = false
    set cancelOrder[i] = false
    set cmdId[i] = 0
    set cmdUnit[i] = 0
    set focus[i] = 0
    set stun[i] = 0
    set slow[i] = 0
    set lifetime[i] = 0
endfunction

function Spawn takes integer i, integer kind, real x, real y returns nothing
    local integer team = 0
    local unit u
    if Blue(i) then
        set color[i] = "|cff74c8ff"
    else
        set team = 1
        set color[i] = "|cffff8270"
    endif
    set u = CreateUnit(Player(team),model[kind],x,y,180.*I2R(team))
    set fighter[i] = u
    set role[i] = kind
    set hp[i] = maxLife[kind]
    call SetUnitColor(u,ConvertPlayerColor(1-team))
    if kind <= 3 then
        call SuspendHeroXP(u,true)
        call UnitModifySkillPoints(u,-GetHeroSkillPoints(u))
        call UnitAddAbility(u,spellCode[kind*2-1])
        call UnitAddAbility(u,spellCode[kind*2])
    else
        set lifetime[i] = 150
        call SetUnitScale(u,0.85,0.85,0.85)
    endif
    call BlzSetUnitMaxHP(u,hp[i])
    call SetWidgetLife(u,I2R(hp[i]))
    call BlzSetUnitArmor(u,0.)
    call BlzSetUnitAttackCooldown(u,interval[kind],0)
    call SetUnitAcquireRange(u,850.)
    call TriggerRegisterUnitEvent(combat,u,EVENT_UNIT_DAMAGED)
    call Cell(i,0,color[i]+job[kind]+"|r")
    call ShowLife(i)
    call Cell(i,2,I2S(ac[kind]))
    call Cell(i,4,"--")
    set u = null
endfunction

function Summon takes integer a returns nothing
    local integer i = 7
    local integer j = 1
    local real x = GetUnitX(fighter[a])+105.
    local real y = GetUnitY(fighter[a])-80.
    if not Blue(a) then
        set i = 8
        set x = x-210.
    endif
    loop
        exitwhen j > 8
        if cmdUnit[j] == i then
            set cmdId[j] = 0
            set cmdUnit[j] = 0
        endif
        if focus[j] == i then
            set focus[j] = 0
        endif
        set j = j+1
    endloop
    call RemoveActor(i)
    call Spawn(i,4,x,y)
    call EffectAt("Abilities\\Spells\\Human\\WaterElemental\\WaterElemental.mdl",GetUnitX(fighter[i]),GetUnitY(fighter[i]))
    call Attack(i,Nearest(i))
endfunction

function Blast takes integer a, integer k, real x, real y, real r, integer dmg returns nothing
    local integer b = 1
    loop
        exitwhen b > 8
        if Enemies(a,b) and AtPoint(b,x,y,r) then
            call Strike(a,b,k,dmg,false)
        endif
        set b = b+1
    endloop
endfunction

function Cast takes integer a, integer k, integer b, real x, real y returns nothing
    local integer cd = CoolIndex(a,k)
    local real ux = GetUnitX(fighter[a])
    local real uy = GetUnitY(fighter[a])
    local integer j = 0
    local real angle
    if phase != FIGHT or frozen or hp[a] <= 0 or stun[a] > 0 or cooldown[cd] > 0 then
        return
    endif
    if k == 1 and not Enemies(a,b) then
        return
    endif
    set cooldown[cd] = duration[k]
    call ShowLife(a)
    call Status(a,label[k])
    if k == 1 then
        call ClearHammer(a)
        set aim[a] = b
        set hammerX[a] = ux
        set hammerY[a] = uy
        set hammer[a] = AddSpecialEffect("Abilities\\Spells\\Human\\StormBolt\\StormBoltMissile.mdl",ux,uy)
        if hammer[a] != null then
            call BlzSetSpecialEffectPosition(hammer[a],ux,uy,85.)
        endif
    elseif k == 2 then
        call EffectAt("Abilities\\Spells\\Human\\Thunderclap\\ThunderClapCaster.mdl",ux,uy)
        call Blast(a,k,ux,uy,300.,10)
    elseif k == 3 then
        // One independent check per enemy, one damage packet per cast.
        call Blast(a,k,x,y,260.,16)
        call EffectAt("Abilities\\Spells\\Human\\Blizzard\\BlizzardTarget.mdl",x,y)
        loop
            exitwhen j >= 8
            set angle = I2R(j)*0.78539816
            call EffectAt("Abilities\\Spells\\Human\\Blizzard\\BlizzardTarget.mdl",x+185.*Cos(angle),y+185.*Sin(angle))
            set j = j+1
        endloop
    elseif k == 4 then
        call Summon(a)
    elseif k == 5 then
        call EffectAt("Abilities\\Spells\\NightElf\\FanOfKnives\\FanOfKnivesCaster.mdl",ux,uy)
        call Blast(a,k,ux,uy,350.,13)
    elseif k == 6 then
        call EffectAt("Abilities\\Spells\\NightElf\\Blink\\BlinkCaster.mdl",ux,uy)
        call SetUnitPosition(fighter[a],x,y)
        call EffectAt("Abilities\\Spells\\NightElf\\Blink\\BlinkTarget.mdl",GetUnitX(fighter[a]),GetUnitY(fighter[a]))
    endif
endfunction

// Point spells are committed only here, never by the button's SPELL_EFFECT.
function GroundTick takes integer a returns nothing
    local integer k = SkillNumber(a,cmdId[a])
    local real x = cmdX[a]
    local real y = cmdY[a]
    if k != 3 and k != 6 then
        return
    endif
    if k == 3 and not AtPoint(a,x,y,800.) then
        if not approaching[a] or GetUnitCurrentOrder(fighter[a]) == 0 then
            set internal = true
            call IssuePointOrder(fighter[a],"move",x,y)
            set internal = false
            set approaching[a] = true
            call Status(a,"接近中")
        endif
        return
    endif
    set planned[a] = false
    set approaching[a] = false
    set cmdType[a] = 0
    set cmdId[a] = 0
    call StopNow(a)
    if k == 6 then
        call SetDestination(a,x,y)
        set x = destX
        set y = destY
    endif
    call SetUnitAnimation(fighter[a],"spell")
    call Cast(a,k,0,x,y)
endfunction

function SpellEffect takes nothing returns nothing
    local integer a = SlotOf(GetTriggerUnit())
    local integer k = SkillNumber(a,GetSpellAbilityId())
    if k == 0 or k == 3 or k == 6 or phase != FIGHT or frozen then
        return
    endif
    set cmdId[a] = 0
    call Cast(a,k,SlotOf(GetSpellTargetUnit()),GetSpellTargetX(),GetSpellTargetY())
endfunction

// Red uses the same six skills, ranges and clocks as blue.
function EnemyTurn takes integer a returns nothing
    local integer b = Nearest(a)
    local integer k = 0
    local real x
    local real y
    local real d
    if b == 0 or stun[a] > 0 then
        return
    endif
    set x = GetUnitX(fighter[b])
    set y = GetUnitY(fighter[b])
    set d = DistanceSq(a,b)
    if a == 4 then
        if cooldown[7] == 0 and d <= 600.*600. then
            set k = 1
        elseif cooldown[8] == 0 and d <= 300.*300. then
            set k = 2
        endif
    elseif a == 5 then
        if cooldown[10] == 0 then
            set k = 4
        elseif cooldown[9] == 0 and d <= 800.*800. then
            set k = 3
        endif
    elseif a == 6 then
        if cooldown[11] == 0 and d <= 350.*350. then
            set k = 5
        elseif cooldown[12] == 0 and d > 350.*350. and d <= 600.*600. then
            set k = 6
        endif
    endif
    if k != 0 then
        call SetUnitAnimation(fighter[a],"spell")
        call Cast(a,k,b,x,y)
    endif
endfunction

function NewBout takes nothing returns nothing
    local integer i = 1
    call CloseSight()
    call PauseTimer(selectionClock)
    set reselect = 0
    set phase = READY
    set elapsed = 0
    set frozen = true
    set pending = 0
    call PauseTimer(cancelTimer)
    call ClearSelection()
    if combat != null then
        call DestroyTrigger(combat)
    endif
    loop
        exitwhen i > 12
        set cooldown[i] = 0
        if i <= 8 then
            call RemoveActor(i)
        endif
        set i = i+1
    endloop
    set combat = CreateTrigger()
    call TriggerAddAction(combat,function ResolveHit)
    set bout = bout+1
    call Spawn(1,1,-235.,0.)
    call Spawn(2,2,-470.,165.)
    call Spawn(3,3,-320.,-205.)
    call Spawn(4,1,235.,0.)
    call Spawn(5,2,470.,165.)
    call Spawn(6,3,320.,-205.)
    set i = 1
    loop
        exitwhen i > 6
        call Park(i)
        set i = i+1
    endloop
    call Cell(7,0,color[1]+"水元素|r")
    call Cell(8,0,color[4]+"水元素|r")
    call Cell(7,2,"12")
    call Cell(8,2,"12")
    call ShowLife(7)
    call ShowLife(8)
    call Recenter()
    call SelectUnit(fighter[1],true)
    call Heading(GOLD+"部署 1.2  /  Esc 开战|r")
    call ClearTextMessages()
    call Note(GOLD+"开局暂停    Esc 开战|r    右键移动或攻击，单选队员后按 Q、W 或点击技能。")
    call Note("战士  锤击 / 敲地    法师  冰风暴 / 水元素    刺客  刀扇 / 闪烁")
    call Note("冰风暴和闪烁按键后用左键确认圆圈，Esc 取消瞄准。")
endfunction

function TogglePause takes nothing returns nothing
    local integer i = 1
    local integer a
    local integer b
    local boolean opening = phase == READY
    if sight != 0 then
        call CloseSight()
        call Note("已取消瞄准")
        return
    endif
    if phase == OVER then
        set frozen = not frozen
        if frozen then
            call Heading("战报暂停  /  Esc 继续")
        else
            call Heading("战报  /  -r 重开")
        endif
        return
    endif
    if not frozen then
        set frozen = true
        loop
            exitwhen i > 8
            if hp[i] > 0 then
                call Park(i)
            endif
            set i = i+1
        endloop
        call Heading(GOLD+"战术暂停  /  Esc 继续|r")
        call Note("右键移动、攻击，或选择技能。每人保留最后一道指令。")
        return
    endif
    call CancelNative()
    call HoldPositions()
    set frozen = false
    set phase = FIGHT
    loop
        exitwhen i > 8
        if hp[i] > 0 then
            set halted[i] = false
            if Blue(i) then
                call SetUnitPropWindow(fighter[i],propAngle[i])
                call SetUnitAcquireRange(fighter[i],850.)
            endif
            call SetUnitTimeScale(fighter[i],1.)
            call Lock(i,stun[i] > 0)
        endif
        set i = i+1
    endloop
    set i = 1
    loop
        exitwhen i > pending
        set a = pendingFrom[i]
        set b = pendingTo[i]
        if Enemies(a,b) then
            call Strike(a,b,0,power[role[a]],false)
        endif
        set i = i+1
    endloop
    set pending = 0
    set i = 1
    loop
        exitwhen i > 8
        if hp[i] > 0 and (Blue(i) or opening) then
            call Replay(i,opening)
        endif
        set i = i+1
    endloop
    call ClearTextMessages()
    call Heading("交锋中  /  Esc 暂停")
endfunction

function Finish takes integer winner returns nothing
    local string msg
    local integer i = 1
    call CloseSight()
    set phase = OVER
    call ClearHammer(1)
    call ClearHammer(4)
    set remaining = 80
    loop
        exitwhen i > 8
        if hp[i] > 0 then
            call Lock(i,true)
        endif
        set i = i+1
    endloop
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

function UnitTick takes integer i returns nothing
    if i > 6 then
        set lifetime[i] = lifetime[i]-1
        if lifetime[i] <= 0 then
            call RemoveActor(i)
            call ShowLife(i)
            return
        endif
    endif
    if slow[i] > 0 then
        set slow[i] = slow[i]-1
        if slow[i] == 0 then
            call SetUnitMoveSpeed(fighter[i],GetUnitDefaultMoveSpeed(fighter[i]))
        endif
    endif
    if stun[i] > 0 then
        set stun[i] = stun[i]-1
        if stun[i] == 0 then
            call DestroyEffect(stars[i])
            set stars[i] = null
            call Lock(i,false)
            if planned[i] then
                call Replay(i,false)
            endif
        endif
    endif
    if cmdType[i] == 3 and planned[i] and stun[i] == 0 then
        call GroundTick(i)
    elseif ModuloInteger(elapsed,5) == 0 and stun[i] == 0 and GetUnitCurrentOrder(fighter[i]) == 0 then
        if not Blue(i) or (cmdId[i] == 0 and not Enemies(i,focus[i])) then
            call Attack(i,Nearest(i))
        endif
    endif
    call ShowLife(i)
endfunction

function Tick takes nothing returns nothing
    local integer i = 1
    if frozen then
        return
    endif
    if phase == FIGHT then
        set elapsed = elapsed+1
        loop
            exitwhen i > 12
            if cooldown[i] > 0 then
                set cooldown[i] = cooldown[i]-1
            endif
            set i = i+1
        endloop
        set i = 1
        loop
            exitwhen i > 8
            if hp[i] > 0 then
                call UnitTick(i)
            endif
            set i = i+1
        endloop
        if elapsed >= 18 and ModuloInteger(elapsed,10) == 8 then
            call EnemyTurn(4)
            call EnemyTurn(5)
            call EnemyTurn(6)
        endif
        if hp[4]+hp[5]+hp[6] == 0 then
            call Finish(1)
        elseif hp[1]+hp[2]+hp[3] == 0 then
            call Finish(2)
        endif
    elseif phase == OVER and autoNext then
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
    local trigger spells = CreateTrigger()
    local trigger moveMouse = CreateTrigger()
    local trigger clickMouse = CreateTrigger()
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
    set job[3] = "刺客"
    set shortName[3] = "刺"
    set maxLife[3] = 68
    set ac[3] = 14
    set bonus[3] = 7
    set power[3] = 7
    set interval[3] = 1.25
    set model[4] = 'hwat'
    set job[4] = "水元素"
    set shortName[4] = "水"
    set maxLife[4] = 35
    set ac[4] = 12
    set bonus[4] = 5
    set power[4] = 5
    set interval[4] = 1.8
    set spellCode[1] = 'A0TQ'
    set spellCode[2] = 'A0TW'
    set spellCode[3] = 'A0MQ'
    set spellCode[4] = 'A0MW'
    set spellCode[5] = 'A0RQ'
    set spellCode[6] = 'A0RW'
    set baseOrder[1] = OrderId("thunderbolt")
    set baseOrder[2] = OrderId("thunderclap")
    set baseOrder[3] = OrderId("stomp")
    set baseOrder[4] = OrderId("waterelemental")
    set baseOrder[5] = OrderId("fanofknives")
    set baseOrder[6] = OrderId("roar")
    set label[1] = "飞锤"
    set label[2] = "敲地"
    set label[3] = "冰风暴"
    set label[4] = "召唤"
    set label[5] = "刀扇"
    set label[6] = "闪烁"
    set duration[1] = 70
    set duration[2] = 80
    set duration[3] = 80
    set duration[4] = 180
    set duration[5] = 60
    set duration[6] = 50
    set cancelTimer = CreateTimer()
    set selectionClock = CreateTimer()
    loop
        exitwhen i > 24
        set rimX[i] = Cos(6.2831853*I2R(i)/24.)
        set rimY[i] = Sin(6.2831853*I2R(i)/24.)
        set i = i+1
    endloop
    set i = 0
    call TriggerRegisterPlayerEvent(moveMouse,Player(0),EVENT_PLAYER_MOUSE_MOVE)
    call TriggerAddAction(moveMouse,function TrackMouse)
    call TriggerRegisterPlayerEvent(clickMouse,Player(0),EVENT_PLAYER_MOUSE_DOWN)
    call TriggerAddAction(clickMouse,function ConfirmSight)
    call TriggerRegisterPlayerUnitEvent(spells,Player(0),EVENT_PLAYER_UNIT_SPELL_EFFECT,null)
    call TriggerAddAction(spells,function SpellEffect)
    call TriggerRegisterPlayerUnitEvent(orders,Player(0),EVENT_PLAYER_UNIT_ISSUED_ORDER,null)
    call TriggerRegisterPlayerUnitEvent(attacks,Player(0),EVENT_PLAYER_UNIT_ATTACKED,null)
    call TriggerRegisterPlayerUnitEvent(attacks,Player(1),EVENT_PLAYER_UNIT_ATTACKED,null)
    call TriggerAddAction(attacks,function OnAttack)
    call TriggerRegisterPlayerUnitEvent(orders,Player(0),EVENT_PLAYER_UNIT_ISSUED_TARGET_ORDER,null)
    call TriggerRegisterPlayerUnitEvent(orders,Player(0),EVENT_PLAYER_UNIT_ISSUED_POINT_ORDER,null)
    call TriggerAddAction(orders,function Remember)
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
    call TimerStart(CreateTimer(),0.03125,true,function Motion)
    set moveMouse = null
    set clickMouse = null
    set spells = null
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
    call SetMapName("D20  |  战术暂停  1.2")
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
