-- No preview module (Workshop report, 2026-12-15). Exercise a cold open,
-- layout, scrolling, input and close without borrowing a populated cache.
local S = KnoxSettings
assert(not KnoxSettingsPics.ready)
S.open()
local win = S.instance
assert(win and win.L)
for i, page in ipairs(S.PAGES) do
    local r = win:sideRect(i)
    win:onMouseDown(r[1] + 5, r[2] + 2)
    win:onMouseUp(r[1] + 5, r[2] + 2)
    assert(win.page == page, page)
    for frame = 1, 4 do
        clock = clock + 150
        win:prerender()
        win:render()
        win:onMouseWheel(-1)
    end
end
win:close()
clock = clock + 301
win.modal:prerender()
win.modal:render()
assert(not S.instance)
print("settings without previews: " .. #S.PAGES .. " pass, 0 FAIL")
