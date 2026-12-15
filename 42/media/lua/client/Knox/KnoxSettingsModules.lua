-- Settings 2.0, 2026-12-07: isolated samples for the eleven module cards.
require "Knox/KnoxSettingsModuleArt"
if not KnoxSettingsPics then pcall(require, "Knox/KnoxSettingsPics") end
local A = KnoxSettingsModuleArt
local P, T = KnoxFirstRunPics, KnoxTheme
local K = P.kit
KnoxSettingsModules = KnoxSettingsModules or {}
local M = KnoxSettingsModules
M.groups = {{id = "out", list = {"menu", "newgame"}}, {id = "game", list = {
    "inventory", "tooltips", "menus", "rmenu", "hotbar", "fluids", "stove", "dashboard", "generator"}}}
local dims = {inventory = {594,219}, newgame = {422,268}, hotbar = {406,128}, tooltips = {672,240,1.28},
    menus = {900,416}, rmenu = {340,389,1.45}, stove = {792,202}}
local heights = {menu = 647, generator = 565, fluids = 485, menus = 452, rmenu = 600}
function M.height(id) return heights[id] or 352 end

local function inside(x,y,a,b,w,h)
    return x and x >= a and y >= b and x < a+w and y < b+h
end
-- Keep pointer and keyboard hit regions in the same scene coordinates.
local function control(s,id,x,y,w,h,covered)
    if not id then return false end
    s.count=s.count+1
    local r=s.controls[s.count]
    if not r then r={} s.controls[s.count]=r end
    r.id,r.x,r.y,r.w,r.h=id,x,y,w,h
    local hot=s.focus==s.count or (not covered and not s.focus and inside(s.mx,s.my,x,y,w,h))
    if hot then s.target=id end
    return hot
end
local function clamp(v) return math.max(0,math.min(1,v)) end
local function ease(t) t=clamp(t) return t*t*(3-2*t) end
local function cursor(s, x, y)
    KnoxSettingsPics.drawCursor(s.ui, K.sx(x), K.sy(y))
end
local scenes={}
local MODE_HOLD = 1.6
local modeInk = {{4, 37, 453, 500}, {66, 12, 389, 497}, {17, 12, 443, 504}}
local function chooseMode(s, mode)
    s.modeFrom = s.modeSlide or s.mode or 0
    s.mode, s.modeTurn, s.modeNext = mode, s.time, s.time + MODE_HOLD
end

-- Draw the mockup's mode plates at screen resolution, with the game's own pictures and translated titles.
function scenes.newgame(ui,s)
    if not s.modeRows and GameMode then
        s.modeRows = {}
        for i, mode in ipairs({GameMode.SANDBOX, GameMode.APOCALYPSE, GameMode.EXTINCTION}) do
            local tex = P.tex(mode:getThumbnail())
            s.modeRows[i] = {tex = tex, title = T.upper(getText(mode:getTitle()))}
        end
    end
    local animate = T.animOn("anim.newgame")
    if not s.modeNext or not animate or inside(s.mx, s.my, 8, 8, 406, 252) then
        s.modeNext = s.time + MODE_HOLD
    elseif s.time >= s.modeNext then
        chooseMode(s, ((s.mode or 0) + 1) % 3)
    end
    local selected = s.mode or 0
    local progress = animate and s.modeTurn and clamp((s.time - s.modeTurn) / .26) or 1
    local from = s.modeFrom or selected
    s.modeSlide = selected + (from - selected) * (1 - progress)^3
    local c = T.color
    for i=0,2 do
        local y = 8 + i * 86
        control(s, i + 1, 8, y, 406, 80)
        local active = i == selected
        K.box(8, y, 406, 80, active and c.header or c.window)
        K.frame(8, y, 406, 80, c.tileEdge, 2)
        K.box(24, y + 12, 99, 56, c.cell)
        K.frame(24, y + 12, 99, 56, active and c.accent or c.border, 1)
        local row = s.modeRows and s.modeRows[i + 1]
        if row then
            local tex = row.tex
            local tw, th = tex and tex:getWidth() or 0, tex and tex:getHeight() or 0
            if tw > 0 and th > 0 then
                local k = math.min(97 / tw, 54 / th)
                local ink = modeInk[i + 1]
                local x = 73.5 - (ink[1] + ink[3]) * .5 * k
                local top = y + 40 - (ink[2] + ink[4]) * .5 * k
                local px, py = K.sx(x), K.sy(top)
                ui:drawTextureScaled(tex, px, py, K.sx(x + tw * k) - px, K.sy(top + th * k) - py,
                    active and 1 or .58, 1, 1, 1)
            end
            K.txt(row.title, 135, y + 40, 21, 600, active and c.bright or c.dim)
        end
    end
    local y = 8 + s.modeSlide * 86
    K.frame(8, y, 406, 80, c.accent, 2)
    K.box(8, y, 4, 80, c.accent)
end
local function tileFor(ui,key,cat,w,h,count)
    local item=KnoxSettingsPics.previewItem(ui,key)
    return {icon=item and item:getTex(),cat=cat,w=w,h=h,n=count or 0}
end
local function bitOn(mask,bit) return math.floor(mask/bit)%2==1 end
local function gridX(side) return side==0 and 353 or 0 end
local function itemOrigin(entry,side)
    local at=entry[5]
    return gridX(side)+at[side*2+1]*48,27+at[side*2+2]*48
end
local invTypes={{"Base.Milk","food"},{"Base.Torch","tool"},{"Base.Jacket_Padded","clo"},{"Base.Plank","mat"}}
local invIndexByBit={[1]=1,[2]=2,[4]=3,[8]=4}
local QUICK_MOVE_TIME=.42
-- Item, duration, pickup, release, and optional second item in the mockup's demo.
local invMoves={{2,1.35,.46,1.15},{4,1.35,.46,1.15},{1,1.45,.56,.98,0,"shift+lmb","quick"},
    {1,1.45,.56,.98,0,"shift+lmb","quick"},{1,2.45,1.53,2.23,3,"ctrl+lmb","select"},{2,1.35,.46,1.15},
    {1,2.45,1.58,2.23,3,"lmb","band"},{4,1.35,.46,1.15}}
local function glide(x,y,tx,ty,age,start,finish)
    local k=ease((age-start)/(finish-start))
    return x+(tx-x)*k,y+(ty-y)*k
end
local function inventoryDemo(s)
    local age=s.time%13.8
    local mask,px,py=0,344,211
    for _,move in ipairs(invMoves) do
        local id,duration,pick,drop,extra=move[1],move[2],move[3],move[4],move[5]
        local bit=2^(id-1)
        local side=bitOn(mask,bit) and 1 or 0
        local x,y=itemOrigin(A.inv[id],side)
        local tx,ty=itemOrigin(A.inv[id],1-side)
        local delta=side==0 and bit or -bit
        if extra and extra>0 then
            local second=2^(extra-1)
            delta=delta+(bitOn(mask,second) and -second or second)
        end
        local gesture=move[7]
        if age<duration then
            local mx,my=glide(px,py,x+24,y+24,age,0,.34)
            local bx,by,marked
            if gesture=="select" and age>=.52 and age<1.53 then
                local sx,sy=itemOrigin(A.inv[extra],side)
                if age<1.01 then mx,my=glide(x+24,y+24,sx+24,sy+24,age,.52,.87)
                else mx,my=glide(sx+24,sy+24,x+24,y+24,age,1.01,1.44) end
                marked=age<1.01 and id or extra
            elseif gesture=="band" and age<1.58 then
                bx,by=gridX(side)+5.85*48,126
                if age<.49 then mx,my=glide(px,py,bx,by,age,0,.36)
                elseif age<1.25 then mx,my=glide(bx,by,gridX(side)+7,34,age,.49,1.16)
                else mx,my=glide(gridX(side)+7,34,x+24,y+24,age,1.25,1.48) end
                if age<.49 or age>=1.25 then bx,by=nil,nil end
                if age>=1.25 then marked=extra end
            end
            if age>=pick and gesture~="quick" then mx,my=glide(x+24,y+24,tx+24,ty+24,age,pick,drop-.17) end
            if age>=drop then mask=mask+delta end
            local showing=age>=pick and age<drop and id or nil
            local landed=age>=drop and id or nil
            return mask,showing,side,extra,age,move[6],mx,my,gesture,pick,drop,bx,by,marked,landed
        end
        mask=mask+delta
        if gesture=="quick" then px,py=x+24,y+24 else px,py=tx+24,ty+24 end
        age=age-duration
    end
    local k=ease(age/.6)
    return mask,nil,nil,nil,age,nil,px+(344-px)*k,py+(211-py)*k
end
local function previewHint(s,key,x,y)
    if not s.hints then s.hints={} end
    local text=s.hints[key]
    if not text then
        text=KnoxControls and T.upper(KnoxControls.label(key)) or T.upper(key)
        s.hints[key]=text
    end
    P.previewKeyHint(x,y,text,"")
end
local function tileHover(s,x,y,tile)
    return inside(s.mx,s.my,x,y,tile.w*48,tile.h*48)
end
local function drawQuickMove(ui,entry,side,source,target,progress)
    local x,y=itemOrigin(entry,side)
    local tx,ty=itemOrigin(entry,1-side)
    K.tile(x,y,source,.4)
    K.frame(x+1,y+1,source.w*48-1,source.h*48-1,T.color.accent,2)
    local sx,sy=K.sx(x+1),K.sy(y+1)
    T.progress(ui,sx,sy,K.sx(x+source.w*48)-sx,K.sy(y+source.h*48)-sy,progress)
    local dx,dy=K.sx(tx+1),K.sy(ty+1)
    T.target(ui,dx,dy,K.sx(tx+target.w*48)-dx,K.sy(ty+target.h*48)-dy)
    T.turnBadge(ui,dx,dy,1)
end
function scenes.inventory(ui,s)
    if not s.tiles then
        s.tiles={}
        for i,v in ipairs(invTypes) do
            local size=A.inv[i]
            s.tiles[i]={tileFor(ui,v[1],v[2],size[1],size[2]),tileFor(ui,v[1],v[2],size[3],size[4])}
        end
        s.invNails=tileFor(ui,"Base.Nails","mat",1,1,24)
        s.invBeans=tileFor(ui,"Base.TinnedBeans","food",1,1)
    end
    local mask,held,heldSide,extra,age,hint,mx,my,gesture,pick,drop,bx,by,marked,landed=s.bits or 0
    if s.quickItem then
        local bit=2^(s.quickItem-1)
        local side=bitOn(mask,bit) and 1 or 0
        age=s.time-s.quickAt
        if age>=QUICK_MOVE_TIME or not T.animOn() then
            mask=mask+(side==0 and bit or -bit)
            s.bits,landed,drop,s.quickItem=mask,s.quickItem,QUICK_MOVE_TIME,nil
        else
            held,heldSide,gesture,pick,drop=s.quickItem,side,"quick",0,QUICK_MOVE_TIME
        end
    elseif s.bits==nil and T.animOn() then
        mask,held,heldSide,extra,age,hint,mx,my,gesture,pick,drop,bx,by,marked,landed=inventoryDemo(s)
    end
    s.shown=mask
    local dropSide,dropCols,dropCells
    if held and gesture~="quick" then
        if not bitOn(mask,32) and inside(mx,my,gridX(0),27,240,192) then dropSide,dropCols=0,5
        elseif not bitOn(mask,64) and inside(mx,my,gridX(1),27,336,192) then dropSide,dropCols=1,7 end
        if dropSide then
            dropCells=s.dropCells or {}
            s.dropCells=dropCells
            for key in pairs(dropCells) do dropCells[key]=nil end
        end
    end
    for side=0,1 do
        local x=gridX(side)
        local w=side==0 and 241 or 337
        local closed=bitOn(mask,side==0 and 32 or 64)
        KnoxSettingsPics.moduleInventoryHead(x,w,side==0)
        if not closed then
            K.cells(x,27,side==0 and 5 or 7,192,true)
            local sorted=bitOn(mask,16)
            local tx=side==0 and x+144 or x+(sorted and 48 or 144)
            local ty=side==1 and 171 or (sorted and 171 or 27)
            local tile=side==0 and s.invNails or s.invBeans
            K.tile(tx,ty,tile,nil,nil,nil,tileHover(s,tx,ty,tile))
            if side==dropSide then K.take(dropCells,dropCols,(tx-x)/48,(ty-27)/48,tile.w,tile.h) end
        end
        control(s,side==0 and 32 or 64,x+w-24,4,20,16)
        control(s,16,x+w-44,4,20,16)
    end
    for i,entry in ipairs(A.inv) do
        local bit=2^(i-1)
        local side=bitOn(mask,bit) and 1 or 0
        if not bitOn(mask,side==0 and 32 or 64) and i~=held and not (held and i==extra) then
            local x,y=itemOrigin(entry,side)
            local tile=s.tiles[i][side+1]
            if side==dropSide then K.take(dropCells,dropCols,(x-gridX(side))/48,(y-27)/48,tile.w,tile.h) end
            local hovered=tileHover(s,x,y,tile)
            if not bitOn(mask,side==0 and 64 or 32) then
                hovered=control(s,bit,x,y,tile.w*48,tile.h*48) or hovered
            end
            if landed and (i==landed or i==extra) and T.animOn("anim.settle") and not hovered then K.settled(x,y,tile,age-drop)
            else K.tile(x,y,tile,nil,nil,nil,hovered) end
            if marked and (i==1 or i==marked) then
                K.frame(x+1,y+1,tile.w*48-1,tile.h*48-1,T.color.accent,1)
            end
        end
    end
    if bx then
        local x,y,w,h=math.min(bx,mx),math.min(by,my),math.abs(bx-mx),math.abs(by-my)
        if w+h>=5 then
            K.box(x,y,w,h,T.color.accent,.1)
            K.frame(x,y,w,h,T.color.accent,1,.9)
        end
    end
    if held then
        local before,after=s.tiles[held][heldSide+1],s.tiles[held][2-heldSide]
        if gesture=="quick" then
            drawQuickMove(ui,A.inv[held],heldSide,before,after,(age-pick)/(drop-pick))
        else
            local k=T.animOn("anim.sway") and ease((age-.72)/.13) or (age>=.72 and 1 or 0)
            local tile=age>=.72 and after or before
            if dropSide then
                local gx=gridX(dropSide)
                local col,row=math.floor((mx-gx)/48),math.floor((my-27)/48)
                local valid=K.fits(dropCells,dropCols,4,col,row,tile.w,tile.h)
                local c=valid and T.color.ok or T.color.bad
                local x,y=gx+col*48+1,27+row*48+1
                local w,h=math.min(tile.w,dropCols-col)*48-1,math.min(tile.h,4-row)*48-1
                K.box(x,y,w,h,c,.22)
                K.frame(x,y,w,h,c,1)
            end
            K.heldTile(mx-24,my-24,(before.w+(after.w-before.w)*k)*48-1,(before.h+(after.h-before.h)*k)*48-1,
                tile,1)
            if extra and extra>0 then K.txt("+1",mx,my-30,15,600,T.color.accent)
            elseif before.w~=after.w and age>=.72 and age<1.07 then P.previewKeyHint(mx+10,my-27,"R","") end
        end
    end
    if mx then
        if hint and age>=.35 and age<1.22 then previewHint(s,hint,mx+12,my-25) end
        cursor(s,mx,my)
    end
end
local function hotSlotAt(x,y)
    for i,left in ipairs(A.hotX) do
        if inside(x,y,left,A.hotY,A.hotSize,A.hotSize) then return i end
    end
end
local hotSlotBindings={"Hotbar 1","Hotbar 2","Hotbar 3","Hotbar 4"}
function M.hotbarPositionForKey(ui,key)
    local entry=ui.moduleUnder
    if ui.page~="modules" or not entry or entry.key~="hotbar" or not ui.want.hotbar or key<=0 then return end
    local core=getCore()
    for pos,binding in ipairs(hotSlotBindings) do
        if core:getKey(binding)==key then return pos end
    end
end
local function selectHotSlot(s,item)
    local bits=s.bits or s.shown
    s.bits=math.floor(bits/5)*5+(bits%5==item and 0 or item)
    s.hotPressedAt=s.time
end
function M.hotbarKey(ui,key)
    local pos=M.hotbarPositionForKey(ui,key)
    if not pos then return false end
    local s=ui.moduleUnder.sample
    local item=s.hotShown and s.hotShown[pos]
    if item and item~=4 and not ui.moduleSlotDrag then selectHotSlot(s,item) end
    return true
end
function scenes.hotbar(ui,s)
    local t=(s.time-(s.hotIdleAt or 0))%10.15
    local live=s.bits==nil and T.animOn()
    local picked=live and (t>=4.48 and 0 or t>=3.17 and 3 or t>=1.86 and 2 or t>=.55 and 1 or 0) or 0
    local demoMove=live and not s.hotManual
    local changed=demoMove and t>=7.07 and t<9.36
    s.shown=s.bits or ((changed and 5 or 0)+picked)
    if not s.hotOrder then
        s.hotShifted,s.hotOrder={3,1,2,4},{1,2,3,4}
    end
    local order=s.hotManual or (s.shown>=5 and s.hotShifted or s.hotOrder)
    s.hotShown=order
    local age=t-(t>=7.58 and 7.58 or 5.29)
    local moving=demoMove and age>=.66 and age<1.78
    local selected=s.shown%5
    local pri=selected==1 and .55 or selected==2 and 1.86 or 3.17
    local since=live and t-pri or s.time-(s.hotPressedAt or 0)
    local settle=T.animOn("anim.settle") and clamp(since/.16) or 1
    local drag=ui.moduleSlotDrag
    if drag and drag.sample==s then
        local mx,my=ui:getMouseX(),ui:getMouseY()
        drag.moved=drag.moved or math.abs(mx-drag.x)+math.abs(my-drag.y)>=6
    else drag=nil end
    local omit=drag and drag.moved and drag.from or (moving and (changed and 1 or 3) or nil)
    KnoxSettingsPics.moduleHotbar(ui,0,58,1,omit,false,order,selected,settle)
    for i,x in ipairs(A.hotX) do
        if order[i]~=4 then control(s,order[i],x,A.hotY,A.hotSize,A.hotSize) end
    end
    if drag and drag.moved then
        local mx,my=(ui:getMouseX()-s.x)/s.scale,(ui:getMouseY()-s.y)/s.scale
        local to=hotSlotAt(mx,my)
        KnoxSettingsPics.moduleHotbarDrag(ui,order[drag.from],mx-28,my-28,to and A.hotX[to])
    elseif demoMove and age>=0 and age<2.21 then
        local start,finish=A.hotX[3]+28,A.hotX[1]+28
        if t>=7.58 then start,finish=finish,start end
        local k=ease((age-.87)/.68)
        local x=start+(finish-start)*k
        local y=A.hotY+28-44*(1-ease(age/.40))-20*ease((age-.62)/.25)*(1-ease((age-1.55)/.14))-44*ease((age-1.78)/.43)
        if moving then
            local to=hotSlotAt(x,A.hotY)
            KnoxSettingsPics.moduleHotbarDrag(ui,3,x-28,y-28,to and A.hotX[to])
        end
        if age>=.39 and age<1.78 and KnoxControls then
            local binding=KnoxControls.get("hotbarMove")
            if binding~=s.hotBinding then
                s.hotBinding=binding
                local key=T.upper(KnoxControls.label(binding))
                if key=="LMENU" or key=="RMENU" then key="ALT" end
                s.hotHint=binding~="" and key.."+"..T.upper(KnoxControls.label("lmb")) or nil
            end
            if s.hotHint then P.previewKeyHint(x+14,y-28,s.hotHint,"") end
        end
        cursor(s,x,y)
    elseif live then
        local key=t>=4.38 and t<4.86 and 3 or (selected>0 and t-pri<.38 and selected)
        if key then
            for pos,item in ipairs(order) do
                if item==key then P.previewKeyHint(A.hotX[pos]+18,14,K.num(pos),"") break end
            end
        end
    end
end
local tips = {
    {"tip_jacket","Base.Jacket_Padded","clo",2,2,0,0,78,36}, {"tip_beans","Base.TinnedBeans","food",1,1,0,2,33,113},
    {"tip_tape","Base.DuctTape","mat",1,1,1,3,78,160}, {"tip_nails","Base.Nails","mat",1,1,3,2,176,113,24},
    {"tip_axe","Base.Axe","wpn",1,4,4,0,222,83}, {"tip_backpack","Base.Bag_Schoolbag","clo",2,2,2,0,176,36}}
tips[1].condition = 8
tips[3].remaining = .4
tips[5].condition = 6
for _, tip in ipairs(tips) do tip.w, tip.h = tip[4], tip[5] end
local function sceneView(ui,s)
    local view=s.sceneView or {}
    s.sceneView=view
    local b=ui.knoxClipBound
    local left,top,right,bottom=K.sx(s.left),K.sy(s.top),K.sx(s.right),K.sy(s.bottom)
    if b then
        left,top=math.max(left,b[1]),math.max(top,b[2])
        right,bottom=math.min(right,b[1]+b[3]),math.min(bottom,b[2]+b[4])
    end
    view[1],view[2],view[3],view[4]=left,top,math.max(0,right-left),math.max(0,bottom-top)
    return view
end
function scenes.tooltips(ui,s)
    local time=T.animOn() and s.time or 0
    local i=math.floor(time/3.19)%6+1
    local age=time%3.19
    local auto=not s.mx
    local selected=auto and age<2.9 and i or nil
    K.cells(216,24,5,192,true)
    if not s.tipTiles then
        s.tipTiles={}
        for n,v in ipairs(tips) do s.tipTiles[n]=tileFor(ui,v[2],v[3],v[4],v[5],v[10]) end
    end
    for n,v in ipairs(tips) do
        local x,y=216+48*v[6],24+48*v[7]
        K.tile(x,y,s.tipTiles[n])
        if control(s,n,x,y,48*v[4],48*v[5]) then selected=n end
        if selected==n then ui:drawRect(K.sx(x+1),K.sy(y+1),v[4]*48*s.scale-1,v[5]*48*s.scale-1,.06,1,1,1) end
    end
    local v=tips[i]
    local nextTip=tips[i%6+1]
    local k=ease((age-2.9)/.29)
    local mx=s.mx or 216+v[8]+(nextTip[8]-v[8])*k
    local my=s.my or 24+v[9]+(nextTip[9]-v[9])*k
    if s.focus and selected then mx,my=216+tips[selected][8],24+tips[selected][9] end
    if selected and ui.want.tooltips then
        local tip=tips[selected]
        if selected~=s.tip then s.tip=selected s.tipAt=s.time end
        KnoxSettingsPics.moduleTip(ui,s,tip,sceneView(ui,s),K.sx(mx+24),K.sy(my+24),s.last)
    else s.tip=nil end
    if auto and T.animOn() then cursor(s,mx,my) end
end
local contextItems={
    {"contextApple","Base.Apple","food",1,1,"food"},{"contextBandage","Base.Bandage","med",1,1,"bandage"},
    {"contextPills","Base.Pills","med",1,1,"medicine"},{"contextJacket","Base.Jacket_Padded","clo",2,2,"jacket"},
    {"contextTape","Base.DuctTape","mat",1,1,"material"},{"contextPistol","Base.Pistol","wpn",1,2,"weapon"},
    {"contextScrewdriver","Base.Screwdriver","tool",1,2,"tool"},
}
local function overContextPanel(panel,x,y)
    return panel and inside(x,y,panel:getX(),panel:getY(),panel:getWidth(),panel:getHeight())
end
function scenes.menus(ui,s)
    local t=T.animOn() and s.time or .47
    local i=math.floor(t/2.45)%#A.demo+1
    local pose=A.demo[i]
    local age=t%2.45
    local from,to,k
    if age<.46 then from,to,k=A.demo[(i-2+#A.demo)%#A.demo+1][4],pose[2],ease(age/.35)
    elseif age<1.38 then from,to,k=pose[2],pose[3],ease((age-.77)/.37)
    else from,to,k=pose[3],pose[4],ease((age-1.38)/.3) end
    local mx=s.mx or from[1]+(to[1]-from[1])*k
    local my=s.my or from[2]+(to[2]-from[2])*k
    local index=age>=.46 and pose[1] or 0
    if s.mx then s.menu=s.menu or index index=s.menu else s.menu=nil end
    if not s.contextTiles then
        s.contextTiles={}
        for n,v in ipairs(contextItems) do s.contextTiles[n]=tileFor(ui,v[2],v[3],v[4],v[5]) end
        s.contextName=T.upper(getItemNameFromFullType("Base.Bag_DuffelBag"))
    end
    K.box(269,34,361,348,T.color.window,.96)
    K.frame(269,34,361,348,T.color.accent,1,.5)
    K.lootHeader(270,35,359,s.contextName,"7x6")
    K.cells(281,71,7,288,true)
    local m=A.context[index]
    s.contextPanel=nil
    if m and ui.want.menus then
        local b=m.box
        if s.lastMenu~=index then s.lastMenu=index s.menuAt=s.time end
        local opacity=T.animOn("anim.rmb") and clamp((s.time-s.menuAt)/.11) or 1
        local item=contextItems[index]
        s.contextPanel=KnoxSettingsPics.moduleContext(ui,item[1],item[2],item[6],sceneView(ui,s),
            K.sx(b[1]),K.sy(b[2]),K.sx(mx),K.sy(my),opacity)
    else s.lastMenu=nil end
    local covered=s.mx and overContextPanel(s.contextPanel,K.sx(s.mx),K.sy(s.my))
    for n,entry in ipairs(A.context) do
        local r=entry.tile
        local hovered=control(s,n,r[1],r[2],r[3],r[4],covered)
        K.tile(r[1]-1,r[2]-1,s.contextTiles[n],nil,nil,nil,hovered)
    end
    if s.contextPanel then
        local tile=m.tile
        K.box(tile[1],tile[2],tile[3],tile[4],T.color.accent,.14)
        K.frame(tile[1],tile[2],tile[3],tile[4],T.color.accent,2)
    end
    if not s.mx and T.animOn() then cursor(s,mx,my) end
end
function scenes.rmenu(ui,s)
    if not ui.want.rmenu or not (KnoxRMenu and KnoxRMenu.preview) then return end
    local r=A.reload
    local count=s.rmenu and s.rmenu.ready and #s.rmenu.rows or r.count
    local moving=T.animOn("anim.rmenu")
    local openMs,closeMs=r.openMs,r.closeMs
    local cycle=320+openMs+count*1220+closeMs+250
    local t=(s.time*1000)%cycle-320
    local index,phase=1,1
    if moving then
        local at=t-openMs
        index=math.max(1,math.min(count,math.floor(at/1220)+1))
        if t<0 then phase=nil
        elseif at<0 then phase=.4+t/1000
        elseif at>=count*1220 then phase=4.4+(at-count*1220)/1000 end
    end
    if s.mx or s.keyFocus then
        index,phase=s.selected or index,1
    else s.selected=nil end
    s.index=index
    if phase then
        local player=KnoxSettingsPics.reloadFixture(ui)
        if player then
            s.moduleSelection=index
            KnoxRMenu.preview(ui,s,player,s.x,s.y,340*s.scale,389*s.scale,s.last*1000,phase)
        end
    end
end

local function guest(ui,s,id,x,y,w,h,z)
    local class=KnoxGeneratorWindow
    if id=="dashboard" then class=KnoxDashboard end
    if not class or not class.makeDemo then return end
    ui.previewGuests=ui.previewGuests or {}
    local panel=ui.previewGuests[id]
    if not panel then
        if id=="dashboard" then panel=class.makeDemo("sedan",false) else panel=class.makeDemo(false,false) end
        ui.previewGuests[id]=panel
    end
    if not panel then return end
    local width=math.min(w-32*z,(id=="dashboard" and 820 or 880)*1.13*z)
    local pw,ph=panel:demoSize(math.floor(width))
    if ph>h-32*z then pw,ph=panel:demoSize(math.floor(width*(h-32*z)/ph)) end
    local b=ui.knoxClipBound
    local v=s.view or {}
    s.view=v
    local top=math.max(y,b and b[2] or y)
    v[1],v[2],v[3],v[4]=x,top,w,math.max(0,math.min(y+h,b and b[2]+b[4] or y+h)-top)
    panel:hostAt(ui,math.floor(x+(w-pw)/2),math.floor(y+(h-ph)/2),v)
    panel.previewFrame=ui.frameMs
end
local function fluidGuest(ui,x,y,w,h,hot)
    if not (KnoxFluidWindow and KnoxFluidWindow.newPreview) then return end
    ui.previewGuests=ui.previewGuests or {}
    local panel=ui.previewGuests.fluids
    if not panel then
        panel=KnoxFluidWindow.newPreview(ui)
        ui.previewGuests.fluids=panel
    end
    if not panel then return end
    local b=ui.knoxClipBound
    local top,bottom=y,y+h
    if b then top,bottom=math.max(top,b[2]),math.min(bottom,b[2]+b[4]) end
    panel:placePreview(x,y,w,h,top,bottom,hot)
    panel.previewFrame=ui.frameMs
end
function M.draw(ui,e,x,y,w,h,z,now,active)
    local id,s=e.key,e.sample
    local dt=s.last and math.min(.1,math.max(0,now-s.last)) or 0
    s.last,s.dt,s.ui=now,dt,ui
    local on=ui.want[id]
    local mx,my=ui:getMouseX(),ui:getMouseY()
    s.time=(s.time or 0)+(on and dt or 0)
    local hot=on and active and not ui.previewScale and inside(mx,my,x,y,w,h)
    if id~="menu" then KnoxSettingsPics.backdrop(ui,x,y,w,h,z) end
    if not on then s.drag,s.keyFocus,s.target,s.quickItem=nil,nil,nil,nil end
    s.opacity=s.opacity or (on and 1 or 0)
    if T.animOn() then s.opacity=clamp(s.opacity+(on and dt or -dt)/.16)
    else s.opacity=on and 1 or 0 end
    if id=="menu" then
        KnoxSettingsPics.moduleMenuVideo(ui,x,y,w,h,on and T.animOn())
    elseif id=="generator" or id=="dashboard" then
        if on then guest(ui,s,id,x,y,w,h,z) end
    elseif id=="fluids" then
        if on then fluidGuest(ui,x,y,w,h,hot) end
        if hot then ui.moduleUnder=e end
    else
        local size=dims[id]
        local scale=math.min(z*(size[3] or 1.13),(w-36*z)/size[1],(h-36*z)/size[2])
        if scale<=0 then return end
        s.x,s.y,s.scale=math.floor(x+(w-size[1]*scale)/2+.5),math.floor(y+(h-size[2]*scale)/2+.5),scale
        s.left,s.right=(x-s.x)/scale,(x+w-s.x)/scale
        s.top,s.bottom=(y-s.y)/scale,(y+h-s.y)/scale
        s.mx,s.my=hot and (mx-s.x)/scale or nil,hot and (my-s.y)/scale or nil
        if not hot and id=="hotbar" and s.bits~=nil and not ui.moduleSlotDrag then
            s.bits,s.hotIdleAt=nil,s.time
        elseif not hot and id=="inventory" and not s.quickItem then
            s.bits=nil
        end
        if not hot or mx~=s.lastX or my~=s.lastY then s.focus,s.keyFocus=nil,nil end
        s.lastX,s.lastY=mx,my
        s.controls=s.controls or {}
        s.target,s.count=nil,0
        K.at(ui,s.x,s.y,scale)
        if scenes[id] then scenes[id](ui,s) else M.machine(ui,s,id) end
        if s.focus and s.focus<=s.count then
            local r=s.controls[s.focus]
            K.frame(r.x,r.y,r.w,r.h,T.color.accent,2)
        else s.focus=nil end
        if hot then ui.moduleUnder=e end
    end
    if id~="menu" and s.opacity<1 then
        local a=1-s.opacity
        K.at(ui,x,y,z)
        K.box(0,0,w/z,h/z,T.color.screen,.87*a)
        K.txt(e.off,w/z/2,h/z/2,19,600,T.color.bright,"centre",a)
    end
end
local temp={T.OVEN_TEMPERATURES.stove,T.OVEN_TEMPERATURES.microwave}
local timers={T.OVEN_TIMERS.stove,T.OVEN_TIMERS.microwave}
function M.input(ui,action,dir,x,y)
    local fluid=ui.previewGuests and ui.previewGuests.fluids
    if action=="release" then
        if fluid then fluid.dragging=false end
        if ui.moduleMachineDrag then
            ui.moduleMachineDrag.drag,ui.moduleMachineDrag=nil,nil
        end
        local drag=ui.moduleSlotDrag
        if not drag then return false end
        ui.moduleSlotDrag=nil
        local s=drag.sample
        if x and ui.page=="modules" and ui.want.hotbar and ui:inView(x,y)
            and (drag.moved or math.abs(x-drag.x)+math.abs(y-drag.y)>=6) then
            local to=hotSlotAt((x-s.x)/s.scale,(y-s.y)/s.scale)
            if to and to~=drag.from then table.insert(s.hotManual,to,table.remove(s.hotManual,drag.from)) end
        end
        return true
    end
    if ui.closing or ui.capture or ui.previewScale then return false end
    local e=ui.moduleUnder
    if not e or ui.page~="modules" or not ui.want[e.key] then return false end
    local id,s=e.key,e.sample
    if x and not ui:inView(x,y) then return false end
    if id=="fluids" then
        if not fluid or (action~="click" and action~="wheel") then return false end
        local px,py=(x or ui:getMouseX())-fluid:getX(),(y or ui:getMouseY())-fluid:getY()
        if not inside(px,py,0,0,fluid:getWidth(),fluid:getHeight()) or not fluid:mouseOverWindow(px,py) then return false end
        if action=="click" then return fluid:onMouseDown(px,py) end
        return fluid:previewWheel(dir,px,py)
    end
    local mx,my=s.mx,s.my
    if x then
        mx,my=(x-s.x)/s.scale,(y-s.y)/s.scale
        if not inside(mx,my,s.left,s.top,s.right-s.left,s.bottom-s.top) then return false end
    end
    local n=s.target
    if x and (action=="click" or action=="right") then
        s.focus,s.keyFocus=nil,nil
        n=nil
        for i=s.count,1,-1 do
            local r=s.controls[i]
            if inside(mx,my,r.x,r.y,r.w,r.h) then n=r.id break end
        end
    end
    if id=="hotbar" and action=="click" and x and KnoxControls and KnoxControls.isHeld("hotbarMove") then
        local from=hotSlotAt(mx,my)
        if from and s.hotShown then
            if not s.hotManual then
                local order=s.hotShown
                s.hotManual={order[1],order[2],order[3],order[4]}
            end
            s.bits=s.shown%5
            ui.moduleSlotDrag={sample=s,from=from,x=x,y=y}
            return true
        end
    end
    if id=="rmenu" and (action=="wheel" or action=="arrow") and inside(mx,my,0,0,340,389) then
        local from=s.selected or s.index or 1
        local count=s.rmenu and s.rmenu.ready and #s.rmenu.rows or A.reload.count
        s.selected=(from-1+dir+count)%count+1
        s.keyFocus=action=="arrow"
        return true
    elseif action=="arrow" and s.count>0 then
        s.focus=((s.focus or 0)-1+dir+s.count)%s.count+1
        return true
    elseif action=="adjust" and s.count>0 then
        local r=s.controls[s.focus or 1]
        local part=r.id%10
        if id=="stove" and (part==1 or part==2) then
            local i=math.floor(r.id/10)
            local o=s.ovens[i]
            if part==1 then o.temp=math.max(1,math.min(#temp[i],o.temp+dir))
            else o.timer=math.max(1,math.min(#timers[i],o.timer+dir)) o.started=s.time o.finished=nil end
        else return false end
        return true
    elseif action=="activate" and s.count>0 then
        n=s.controls[s.focus or 1].id
        if id=="menus" then s.menu=n return true end
        if id=="stove" and (n%10==1 or n%10==2) then return true end
        action="click"
    end
    if id=="menus" and (action=="right" or action=="click") then
        if overContextPanel(s.contextPanel,x,y) then return true end
        if action=="right" and n then s.menu=n else s.menu=0 end
        return true
    elseif action=="click" and n then
        if id=="newgame" then chooseMode(s,n-1)
        elseif id=="inventory" then
            if not s.quickItem then
                local item=invIndexByBit[n]
                local controls=KnoxControls
                if item and x and T.animOn() and controls and controls.get("quickMove")==controls.mods().."lmb" then
                    s.bits,s.quickItem,s.quickAt=s.shown,item,s.time
                else s.bits=s.shown+(bitOn(s.shown,n) and -n or n) end
            end
        elseif id=="hotbar" then selectHotSlot(s,n)
        elseif id=="tooltips" then s.time=(n-1)*3.19+.15
        else return M.machineClick(ui,s,id,n,mx) end
        return true
    end
    return false
end

local machineWords
local function words()
    if machineWords then return machineWords end
    local get=function(key) return getText(key) end
    local cap=function(key) return T.upper(get(key)) end
    machineWords={stove=cap("IGUI_Knox_Stove"), microwave=cap("IGUI_Knox_Microwave"),
        temperature=cap("IGUI_Temperature"), timer=cap("IGUI_Timer"), minutes=get("IGUI_Knox_Minutes"),
        noTimer=get("IGUI_Knox_Stove_NoTimer"), on=cap("ContextMenu_Turn_On"), off=cap("ContextMenu_Turn_Off"),
        running=get("IGUI_Knox_Stove_On"), stopped=get("IGUI_Knox_Stove_Off"), open=cap("IGUI_Open")}
    return machineWords
end
local function button(s,id,x,y,w,h,title,primary,chosen)
    local c=T.color
    local hover=control(s,id,x,y,w,h)
    K.box(x,y,w,h,primary and c.accent or c.buttonBg)
    K.frame(x,y,w,h,hover and c.bright or ((primary or chosen) and c.accent or c.tileEdge),1)
    K.txt(title,x+w/2,y+h/2,15,600,primary and c.ink or c.text,"centre")
end
local function window(ui,x,w,h,title)
    local c=T.color
    K.box(x,0,w,h,c.window)
    K.box(x+1,1,w-2,27,c.header)
    K.frame(x,0,w,h,c.tileFrame,1)
    K.box(x+1,28,w-2,1,c.border)
    K.txt(title,x+12,14,14,600,c.bright)
    local left,top=K.sx(x+w-24),K.sy(4)
    T.closeButton(ui,left,top,K.sy(24)-top,false)
end
local function slider(s,id,x,y,w,f,n)
    local c=T.color
    K.box(x,y,w,4,c.line)
    K.box(x,y,math.floor((w-1)*f+.5),4,c.accent)
    for i=0,n-1 do
        local k=i/(n-1)
        K.box(x+math.floor((w-1)*k+.5),y-3,1,10,k<=f and c.accent or c.tileEdge)
    end
    local half=n>0 and 4 or 8
    local hot=control(s,id,x-half,y-8,w+2*half,20)
    K.box(x+math.floor((w-1)*f+.5)-half,y-6,half*2,17,hot and c.bright or c.accent)
end
local unitBand, unitOpts={}, {align="right"}
local function readout(s,key,text,x,y,px,weight,c,immediate,unit)
    local rolls=s.rolls
    if not rolls then rolls={} s.rolls=rolls end
    local roll=rolls[key]
    if not roll then roll={} rolls[key]=roll end
    local font=K.font(weight,px*s.scale)
    local w=T.measure(font,text)
    local h=math.floor(px*1.25*s.scale+.5)
    local right,top=K.sx(x),K.sy(y)-h/2
    if unit then
        -- Units always stay on the baseline. Only the digits go through the roller.
        local uw=T.measure(font,unit)
        unitBand[1],unitBand[2],unitBand[3],unitBand[4]=right-uw,top,uw,h
        unitOpts.font=font
        T.label(s.ui,unit,unitBand,c,unitOpts)
        right=right-uw-math.max(2,math.floor(px*s.scale*.22+.5))
    end
    if immediate or roll.unit~=unit then roll.text,roll.old=text,nil end
    roll.unit=unit
    T.rollNumber(s.ui,roll,text,right-w,top,w,h,c.r,c.g,c.b,1,font)
end
local function ovens(s)
    local w,c=words(),T.color
    local celsius=getCore():isCelsius()
    if not s.ovens then s.ovens={{temp=7,timer=9,on=true,started=s.time},{temp=3,timer=4,on=false}} end
    for i,o in ipairs(s.ovens) do
        local x=(i-1)*408
        local base=i*10
        local title=i==1 and w.stove or w.microwave
        local mins=timers[i][o.timer]
        if o.on and mins>0 then
            mins=math.max(0,mins-math.floor(s.time-o.started))
            if mins==0 then o.on=false o.finished=true end
        end
        if o.finished then mins=0 end
        local noTimer=mins==0 and not o.finished
        if o.wasTemp~=o.temp or o.celsius~=celsius then
            o.wasTemp,o.celsius=o.temp,celsius
            o.tempText=T.ovenTemperatureText(temp[i][o.temp],celsius)
        end
        window(s.ui,x,384,202,title)
        K.txt(w.temperature,x+24,52,14,600,c.dim) readout(s,base+1,o.tempText,x+360,52,14,"head",c.accent)
        K.txt(w.timer,x+24,109,14,600,c.dim)
        readout(s,base+2,noTimer and w.noTimer or K.num(mins),x+360,109,14,"head",c.accent,
            noTimer or o.finished,not noTimer and w.minutes or nil)
        slider(s,base+1,x+24,72,336,(o.temp-1)/(#temp[i]-1),#temp[i])
        slider(s,base+2,x+24,129,336,(o.timer-1)/(#timers[i]-1),#timers[i])
        button(s,base+3,x+24,158,120,30,o.on and w.off or w.on,o.on)
        K.txt(o.on and w.running or w.stopped,x+156,173,15,500,o.on and c.good or c.dim)
    end
end
function M.machineClick(ui,s,id,n,mx)
    if id=="stove" then
        local i=math.floor(n/10)
        local o=s.ovens[i]
        local part=n%10
        if part==0 then return false
        elseif part==3 then o.on=not o.on o.finished=nil o.started=s.time
        else
            s.drag,ui.moduleMachineDrag=n,s
            local f=clamp((mx-24-(i-1)*408)/335)
            if part==1 then o.temp=1+math.floor(f*(#temp[i]-1)+.5)
            else o.timer=1+math.floor(f*(#timers[i]-1)+.5) o.started=s.time o.finished=nil end
        end
    else return false end
    return true
end
function M.machine(ui,s,id)
    if s.drag then
        if isMouseButtonDown(0) then
            M.machineClick(ui,s,id,s.drag,(ui:getMouseX()-s.x)/s.scale)
        else s.drag,ui.moduleMachineDrag=nil,nil end
    end
    if id=="stove" then ovens(s) end
end
function M.knoxHotReload() machineWords=nil end
