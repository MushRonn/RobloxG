--!strict
--[[
	TableUtil.luau
	Shared table helpers for freezing configurations and safe copying.
]]

local TableUtil = {}

function TableUtil.DeepFreeze<T>(tbl: T): T
	if type(tbl) ~= "table" then
		return tbl
	end

	for _, value in pairs(tbl :: any) do
		if type(value) == "table" and not table.isfrozen(value) then
			TableUtil.DeepFreeze(value)
		end
	end

	if not table.isfrozen(tbl :: any) then
		table.freeze(tbl :: any)
	end

	return tbl
end

function TableUtil.ShallowCopy<T>(tbl: T): T
	if type(tbl) ~= "table" then
		return tbl
	end

	local copy = {}
	for key, value in pairs(tbl :: any) do
		copy[key] = value
	end

	return (copy :: any) :: T
end

return table.freeze(TableUtil)
