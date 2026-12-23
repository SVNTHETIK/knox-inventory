-- Author, 13 Dec 2026. A night in the winter bar. Only the seats that the
-- menu filled can speak. A notebook in the profile remembers the branches,
-- never a name, a save path, or anything belonging to a character.
if not KnoxStorage then require "Knox/KnoxStorage" end
if not KnoxTheme then require "Knox/KnoxTheme" end
KnoxBarStories = KnoxBarStories or {}
local S, T = KnoxBarStories, KnoxTheme
-- Author, 2026-12-15: pause interactions on foot while working on the room and plush.
S.walkEnabled = false
local FILE = "knox_bar_stories.txt"
local prefixes = {"A", "B", "C"}
local unlock = {
    {"album", "receipt", "ration", "buck", "note", "A12"},
    {"phone", "dog", "map", "juke", "note", "B12"},
    {"chart", "bench", "phone", "album", "note", "C11"},
}
-- Aim at the visible part, in metres. Slot one lies across the counter.
-- Last two columns are the target radius and the farthest reach of a look.
local sites = {
    {1, -1.75,1.30,.61, .38,2.38}, {1,-1.75,1.12,.13, .32,2.1},
    {2, -2.30,1.12,-5.00, .48,2.45}, {3, 2.70,1.34,-6.95, .48,2.48},
    {"phone",5.86,1.5,1.12, .38,1.97}, {"dog",5.98,1.67,2.09, .39,2.12},
    {"album",-3.30,2.08,-7.93, .57,2.32}, {"buck",-.05,2.26,-7.8, .45,2.45},
    {"ration",-5.17,.54,-7.40, .57,2.2}, {"receipt",3.21,1.27,.84, .34,1.85},
    {"map",-5.95,1.72,-4.75, .72,2.55}, {"chart",2.22,.84,-4.30, .38,1.93},
    {"juke",-.05,.96,-7.50, .47,2.0}, {"bench",5.71,.66,-5.29, .60,2.05},
    {"pot",-.30,.15,-5.55, .42,2.25}, {"darts",-5.84,1.55,1.5, .47,2.2},
    {"mirror",0,1.68,4.14, .64,2.38}, {"note",-2.86,1.13,.68, .21,1.72},
    {"radio",-2.315,1.21,.82, .18,1.52}, {"door",3.82,1.46,-8.0, .48,1.87},
    {"lights",2.40,1.85,-7.9, .18,1.92},
    {"wick",-1.52,1.18,4.03, .23,1.78},
}
local function readBook()
    local t = {}
    local r = KnoxStorage.reader(FILE)
    if r then
        for i = 1, 128 do
            local line = r:readLine()
            if not line then break end
            local k, v = string.match(line, "^([%a%d]+)=(%d+)%s*$")
            if k and tonumber(v) and tonumber(v) >= 1 and tonumber(v) <= 1000000 then t[k] = tonumber(v) end
        end
        r:close()
    end
    return t
end

local function writeBook(t)
    local f = KnoxStorage.writer(FILE)
    if not f then return end
    for k, v in pairs(t) do f:write(k .. "=" .. v .. "\r\n") end
    f:close()
end

local function words(s, id)
    if s.strings[id] then return s.strings[id] end
    local out = {}
    for part in string.gmatch(getText("IGUI_KnoxStorm_" .. id), "[^|]+") do table.insert(out,part) end
    s.strings[id] = out
    return out
end

local function prompt(s, id)
    if s.hints[id] then return s.hints[id] end
    local name = type(id) == "number" and words(s,"Talk")[1] or words(s,id == "lights" and "Flip" or id)[1]
    local str = s.keyName .. "    " .. name
    s.hints[id] = str
    return str
end

function S.enter(b)
    local key = KeybindId and KeybindId.INTERACT and getCore():getKey(KeybindId.INTERACT)
    if not key or key <= 0 then key = Keyboard.KEY_E end
    local name = knoxKeyName and knoxKeyName(key) or (getKeyName and getKeyName(key))
    local ok, book = pcall(readBook)
    b.story = {key=key, keyName=(name and name ~= "" and name) or "E", version=1, open=false,
        book=ok and book or {}, strings={}, hints={}, buttons={}, r={0,0,0,0}, use=isKeyDown(key)}
end

function S.close(b)
    local s = b.story
    s.open, s.target, s.focus, s.caption = false, nil, nil, nil
    s.version = s.version+1
end

local function set(s, text, choices, stage)
    s.stage, s.line, s.choices, s.selected = stage, text, choices, 1
    s.version = s.version+1
end

-- The first ten memories need no clues. Fresh discoveries get first dibs
-- on a seat in the list. A second listen offers the branch not taken yet.
local function topics(s, greeting)
    local who, t = s.target, s.book
    local p, row = prefixes[who], unlock[who]
    local first, second, repeats = {}, {}, {}
    local offset = (t["turn"..p] or 0) % 16
    for rank = 1, 3 do
        for k = 1, 16 do
            local i = (offset + k - 1) % 16 + 1
            if i <= 10 or t[row[i-10]] then
                local id = p .. i
                local n = t[id] or 0
                if rank == 1 and i > 10 and n == 0 then table.insert(first,id)
                elseif rank == 2 and i <= 10 and n == 0 then table.insert(first,id)
                elseif rank == 3 and n > 0 then table.insert(n < 3 and second or repeats,id) end
            end
        end
    end
    local order = first
    for _,id in ipairs(second) do table.insert(order,id) end
    for _,id in ipairs(repeats) do table.insert(order,id) end
    s.topics = order
    local choices = {}
    for i=1,3 do choices[i]=words(s,order[i])[1] end
    set(s, greeting, choices, "topics")
end

local function showQuestion(s, id)
    local a = words(s,id)
    s.page = id
    -- First on the second visit is the answer the player hasn't tried.
    s.reverse = s.book[id] == 1
    set(s,a[2],s.reverse and {a[5],a[3]} or {a[3],a[5]}, "question")
end

function S.start(b, id)
    local s = b.story
    local t = s.book
    if id == "lights" then b:flipGarland() return end
    if id == "wick" then
        b.wickLow = not b.wickLow
        if knoxBarWick then knoxBarWick(b.wickLow) end
        s.caption = prompt(s,b.wickLow and "raise" or "wick")
        s.version = s.version+1
        return
    end
    s.open, s.target, s.focus, s.caption = true, id, nil, nil
    s.exit = words(s,"Exit")[1]
    if type(id) == "number" then
        local c = b.heroAt[id]
        if not c or not c.shownAt then S.close(b) return end
        local hero = c.save and c.save.hero
        s.title = hero and hero ~= "" and hero or words(s,"Seat"..id)[1]
        local pool = words(s,"Hi"..id)
        local k = ((t["hi"..id] or 0) % #pool) + 1
        t["hi"..id] = k
        local line = pool[k]
        if (t.letter == 1 or t.letter == 2) and not t["heard"..id] then
            line = words(s,"After"..id)[t.letter]
            t["heard"..id] = 1
        end
        topics(s,line)
        pcall(writeBook,t)
    else
        s.title = words(s,id)[1]
        if id=="note" and (t.letter==1 or t.letter==2) then
            set(s,words(s,"written"..t.letter)[1],{words(s,"Back")[1]},"end")
        elseif id=="note" and t.phone and t.map and t.receipt and t.dog and t.note then
            showQuestion(s,"last")
        else
            showQuestion(s,id)
        end
    end
end

local function choose(b, i)
    local s = b.story
    if not s.choices[i] then return end
    if s.stage == "topics" then
        showQuestion(s,s.topics[i])
    elseif s.stage == "question" then
        local t, id, who = s.book, s.page, s.target
        local side = s.reverse and 3-i or i
        local was = t[id] or 0
        t[id] = (was == 0 or was == side) and side or 3
        if id == "last" then t.letter = side end
        local reply = words(s,id)[side*2+2]
        if type(who) == "number" then
            t["turn"..prefixes[who]] = tonumber(string.sub(id,2))
            set(s,reply,{words(s,"More")[1],words(s,"End")[1]},"again")
        elseif id=="note" and t.phone and t.map and t.receipt and t.dog then
            set(s,reply,{words(s,"last")[1],words(s,"Back")[1]},"write")
        else
            set(s,reply,{words(s,"Back")[1]},"end")
        end
        pcall(writeBook,t)
    elseif s.stage=="again" and i==1 then
        topics(s,words(s,"Next")[1])
    elseif s.stage=="write" and i==1 then
        showQuestion(s,"last")
    else
        S.close(b)
    end
end

local function near(b,x,y,z,u,v,w)
    local len = math.sqrt(u*u+v*v+w*w)
    if len < .0001 then return nil end
    u,v,w = u/len,v/len,w/len
    x,y,z = x*1.22,y*1.22,z*1.22
    local best, score = nil, 1
    for i=1,#sites do
        local p = sites[i]
        local id = p[1]
        local c = b.heroAt and b.heroAt[id]
        if type(id) ~= "number" or (c and c.shownAt) then
            local dx, dy, dz = p[2]-x, p[3]-y, p[4]-z
            local d2 = dx*dx+dy*dy+dz*dz
            if d2 < p[6]*p[6] then
                local forward = dx*u+dy*v+dz*w
                local r = p[5]+forward*.055
                local err = (d2-forward*forward)/(r*r)
                if forward>0 and forward*forward>d2*.62 and err<score then
                    score, best = err, id
                end
            end
        end
    end
    return best
end

local function edge(s, k, down)
    local hit = down and not s.buttons[k]
    s.buttons[k] = down
    return hit
end

function S.update(b, ex,ey,ez, tx,ty,tz)
    local s, k = b.story, Keyboard
    local use = isKeyDown(s.key)
    local tap = use and not s.use
    s.use = use
    if not s.open then
        local id = near(b,ex,ey,ez,tx-ex,ty-ey,tz-ez)
        if id ~= s.focus then
            s.focus, s.caption = id, id and prompt(s,id=="wick" and b.wickLow and "raise" or id)
            s.version = s.version+1
        end
        if tap and id then S.start(b,id) end
        return
    end
    local up = edge(s,1,isKeyDown(k.KEY_UP))
    local dn = edge(s,2,isKeyDown(k.KEY_DOWN))
    local confirm = edge(s,3,isKeyDown(k.KEY_RETURN))
    local a = edge(s,4,isKeyDown(k.KEY_1))
    local c = edge(s,5,isKeyDown(k.KEY_2))
    local d = edge(s,6,isKeyDown(k.KEY_3))
    if up or dn then
        s.selected = (s.selected-1+#s.choices+(up and -1 or 1)) % #s.choices + 1
        s.version = s.version+1
    elseif a or c or d or confirm or tap then
        choose(b,a and 1 or c and 2 or d and 3 or s.selected)
    end
end

-- Reflow only when a page, the chosen font, or the viewport changes.
local numbers = {"1","2","3"}
local function layout(s,el)
    local f = T.javaFonts and T.makeFont("body",math.max(14,T.cell*.4)) or T.fontText
    local h = T.fontH(f)
    local p = math.max(8,math.floor(h*.8))
    local w = math.floor(math.min(el.width*.88, math.max(el.width*.40, h*33)))
    s.width, s.height, s.font, s.caps, s.drawn = el.width,el.height,T.fontText,T.fontCaps,s.version
    local head = T.fontTab or T.fontCaps
    s.keyH = T.fontH(head)+8
    s.text = {font=f}
    s.right = {font=T.fontCaps,align="right"}
    s.header = {font=head}
    s.keyOpts = {font=head}
    s.pad = p
    if not s.open then
        s.promptW = math.min(T.plateW(s.caption,head),el.width-12)
        return
    end
    s.lineH = h+3
    s.body = T.wrap(s.line,f,w-p*2)
    s.lines = {}
    local total = s.keyH+2*p+#s.body*s.lineH+math.floor(p*.8)
    for i=1,#s.choices do
        local lines = T.wrap(s.choices[i],f,w-p*3-s.keyH-4)
        s.lines[i]=lines
        total=total+math.max(s.keyH,#lines*s.lineH)+6
    end
    s.titleLine = T.wrap(s.title,head,w-p*3-T.measure(T.fontCaps,s.exit))[1]
    s.x,s.y,s.w,s.h = math.floor((el.width-w)/2), math.max(0,math.floor(el.height*.932)-total), w,total
end

local function band(s,x,y,w,h)
    local r=s.r
    r[1],r[2],r[3],r[4]=x,y,w,h
    return r
end

local function fill(el,x,y,w,h,c,a)
    el:drawRect(x,y,w,h,a,c.r,c.g,c.b)
end

function S.draw(b,el)
    local s=b.story
    if not s or not (s.open or s.caption) then return end
    if s.drawn~=s.version or s.width~=el.width or s.height~=el.height or s.font~=T.fontText or s.caps~=T.fontCaps then
        layout(s,el)
    end
    local c,kh=T.color,s.keyH
    if not s.open then
        local x=math.floor((el.width-s.promptW)/2)
        s.keyOpts.fill,s.keyOpts.color,s.keyOpts.edge=c.screen,c.bright,c.tileEdge
        T.plate(el,band(s,x,math.floor(el.height*.82),s.promptW,kh),s.caption,s.keyOpts)
        fill(el,math.floor(el.width*.5)-1,math.floor(el.height*.5)-1,3,3,c.accent,.94)
        return
    end
    local x,y,w,p=s.x,s.y,s.w,s.pad
    fill(el,x,y,w,s.h,c.screen,.94)
    fill(el,x,y,w,2,c.accent,.9)
    y=y+p
    x,w=x+p,w-2*p
    T.label(el,s.titleLine,band(s,x,y,w,kh),c.accent,s.header)
    T.label(el,s.exit,band(s,x,y,w,kh),c.dim,s.right)
    y=y+kh+math.floor(p*.25)
    for i=1,#s.body do
        T.label(el,s.body[i],band(s,x,y,w,s.lineH),c.bright,s.text)
        y=y+s.lineH
    end
    y=y+math.floor(p*.55)
    for i=1,#s.choices do
        local a=s.lines[i]
        local h=math.max(kh,#a*s.lineH)
        local on=s.selected==i
        fill(el,x,y,w,h+4,on and c.header or c.buttonBg,on and 1 or .4)
        s.keyOpts.fill,s.keyOpts.color,s.keyOpts.edge=c.screen,on and c.accent or c.text,on and c.accent or c.tileEdge
        T.plate(el,band(s,x+2,y+2+math.floor((h-kh)/2),kh,kh),numbers[i],s.keyOpts)
        local top=y+2+math.floor((h-#a*s.lineH)/2)
        for j=1,#a do
            T.label(el,a[j],band(s,x+kh+p,top,w-kh-p-4,s.lineH),on and c.bright or c.text,s.text)
            top=top+s.lineH
        end
        y=y+h+6
    end
end
