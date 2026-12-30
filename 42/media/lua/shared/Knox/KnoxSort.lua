-- Author's audit, 2026-12-30. B42's table.sort takes the first pivot
-- recursively. A large ordered preset can exhaust Kahlua's call stack.
-- Leave the game's tables and the order of small selections alone.
function KnoxSort(list, less)
    local n = #list
    if n < 32 then return table.sort(list, less) end
    local scratch
    local width = 1
    while width < n do
        for first = 1, n - width, width * 2 do
            local mid = first + width
            local a, b = list[mid], list[mid - 1]
            local merge
            if less then merge = less(a, b) else merge = a < b end
            if merge then
                -- Copy just the left run. While it has entries left, the
                -- output cursor is always behind the unread right run.
                scratch = scratch or {}
                for i = 1, width do scratch[i] = list[first + i - 1] end
                local last = math.min(n, mid + width - 1)
                local left, right, out = 1, mid, first
                while left <= width and right <= last do
                    a, b = list[right], scratch[left]
                    local takeRight
                    if less then takeRight = less(a, b) else takeRight = a < b end
                    if takeRight then
                        list[out] = a
                        right = right + 1
                    else
                        list[out] = b
                        left = left + 1
                    end
                    out = out + 1
                end
                for i = left, width do
                    list[out] = scratch[i]
                    out = out + 1
                end
            end
        end
        width = width * 2
    end
    return list
end

return KnoxSort
