-- Walk up to each object using the same view as KnoxBarWalk. Keep I/O
-- in the stub's FILES, including the round trip of the choices between visits.
local S, oldText, oldKeys, oldFiles = KnoxBarStories, getText, KEYS, FILES
local checks = 0
local function check(test, why)
    if not test then error(why) end
    checks = checks+1
end
local places = {
    {"album",-3.30,2.08,-7.93},{"buck",-.05,2.26,-7.8},{"ration",-5.17,.54,-7.40},
    {"juke",-.05,.96,-7.5},{"chart",2.22,.84,-4.30},{"bench",5.71,.66,-5.29},
    {"pot",-.3,.15,-5.55},{"darts",-5.84,1.55,1.5},{"mirror",0,1.68,4.14},
    {"radio",-2.315,1.21,.82},{"door",3.82,1.46,-8},{"note",-2.86,1.13,.68},
    {"phone",5.86,1.5,1.12},{"dog",5.98,1.67,2.09},{"map",-5.95,1.72,-4.75},{"receipt",3.21,1.27,.84},
}
for _,lang in ipairs({"RU","EN","CN"}) do
    local source = readfile(MOD .. "/42/media/lua/shared/Translate/"..lang.."/IG_UI.json")
    local messages = {}
    for line in string.gmatch(source,"[^\r\n]+") do
        local k,v = string.match(line, '"(IGUI_KnoxStorm_%w+)"%s*:%s*"(.*)"')
        if k then messages[k]=v end
    end
    getText = function(k) check(messages[k]~=nil, "missing "..lang.." "..k) return messages[k] end
    for ending=1,2 do
        KEYS, FILES = {}, {}
        local b={heroAt={}, clock=1, lights=false,flipGarland=function(self) self.lights=not self.lights end}
        local panel={width=1440,height=810,drawRect=function() end}
        S.enter(b)
        local function aim(x,y,z, fromX, fromZ)
            S.update(b,(fromX or x)/1.22,1.65/1.22,(fromZ or z+1)/1.22,x/1.22,y/1.22,z/1.22)
            S.draw(b,panel)
            check(b.story.key==Keyboard.KEY_E,"drawing kept the interact binding")
        end
        local function key(k)
            KEYS[k]=true
            aim(0,0,0)
            local stage=b.story.stage
            aim(0,0,0)
            check(b.story.stage==stage,"held key")
            KEYS[k]=nil
            aim(0,0,0)
        end
        aim(-1.75,1.30,.61,-1.75,-1.2)
        check(not b.story.focus,"empty seat")
        aim(2.4,1.85,-7.9,1.95,-6.8)
        check(b.story.focus=="lights","switch")
        KEYS.KEY_E=true
        for n=1,2 do aim(2.4,1.85,-7.9,1.95,-6.8) end
        check(b.lights and not b.story.open,"lights toggle once")
        KEYS.KEY_E=nil
        aim(-1.52,1.18,4.03,-1.52,3.0)
        check(b.story.focus=="wick","lamp")
        for n=1,2 do
            KEYS.KEY_E=true
            aim(-1.52,1.18,4.03,-1.52,3.0)
            KEYS.KEY_E=nil
            aim(-1.52,1.18,4.03,-1.52,3.0)
            check(b.wickLow==(n==1),"wick resets")
        end
        for _,p in ipairs(places) do
            local id,x,y,z=p[1],p[2],p[3],p[4]
            local ax,az=x,z+1
            if math.abs(x)>5.5 then ax,az=x+(x>0 and -1 or 1),z end
            if z>3 then az=z-1 end
            aim(x,y,z,ax,az)
            check(b.story.focus==id,"aim at "..id.." got "..tostring(b.story.focus))
            KEYS.KEY_E=true
            aim(x,y,z,ax,az)
            KEYS.KEY_E=nil
            aim(x,y,z,ax,az)
            check(b.story.open and b.story.page==id,"open "..id)
            key("KEY_"..ending)
            check(b.story.book[id]==ending and b.story.line ~= nil,"inspect "..id)
            S.close(b)
        end
        S.start(b,"note")
        check(b.story.page=="last","journal at end")
        key("KEY_"..ending)
        S.close(b)
        S.enter(b)
        check(b.story.book.letter==ending and b.story.book.map==ending,"remember discoveries")
        S.start(b,"note")
        check(b.story.line==messages["IGUI_KnoxStorm_written"..ending],"remember the note")
        S.close(b)
        for seat=1,3 do
            b.heroAt[seat]={shownAt=0,save={hero="Sam"}}
            S.start(b,seat)
            check(b.story.title=="Sam" and b.story.book["heard"..seat]==1,"named reaction")
            key("KEY_UP")
            check(b.story.selected==3,"wrap selection")
            key("KEY_DOWN")
            local seen={}
            for n=1,32 do
                key("KEY_RETURN")
                local id=b.story.page
                check(b.story.stage=="question" and b.story.choices[2]~=nil,"topic")
                if n<=16 then check(not seen[id],"repeated "..id) end
                seen[id]=true
                check(b.story.reverse==(n>16),"unheard branch first "..id)
                key("KEY_1")
                check(b.story.stage=="again" and b.story.line~=nil,"answered "..id)
                key("KEY_1")
            end
            for n=1,16 do
                local id=({"A","B","C"})[seat]..n
                check(b.story.book[id]==3,"both branches of "..id)
            end
            S.close(b)
        end
    end
end
getText, KEYS, FILES=oldText,oldKeys,oldFiles
say("stories: "..checks.." pass, 0 fail")
