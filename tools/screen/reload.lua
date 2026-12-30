local G, T, S = TEST, KnoxTheme, KnoxScreen
local s = G.previous
check("DEV keeps class and open screen", G.class == S and S.instance == s)
check("DEV preserves query", S.search == "abc")
local old, epoch = s.quickSlots[1], T.listEpoch
S.knoxHotReload()
G.frame(s)
check("DEV redraws", T.listEpoch > epoch and old ~= s.quickSlots[1])
check("DEV keeps list IDs", T.listCount == G.listCount)
s:close()
G.previous = nil
check("DEV close releases previous slots", not luaHolds(KnoxQuickSlot, old))
for i = 1, 8 do
    local q = G.start()
    G.frame(q)
    q:close()
    check("no retained screen " .. i, not luaHolds(S, q) and not luaHolds(T, q) and not luaHolds(KnoxQuickSlot, q))
end
check("no extra list IDs on reopen", T.listCount == G.listCount)
print("screen: pass=" .. countChecks() .. " fail=0")
