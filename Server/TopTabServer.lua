local Players=game:GetService("Players")
local SR=require(game.ReplicatedStorage.Modules.SuperRebirthModule)
local function update()
	local ranked={}
	for _,p in ipairs(Players:GetPlayers()) do
		local v=SR.GetRankData(p)
		local top=SR.Find(p,{"leaderstats","Top"})
		if top then
			if v then v.Top=top; table.insert(ranked,v) else top.Value="-" end
		end
	end
	table.sort(ranked,SR.CompareRank)
	local rank,previous=0,nil
	for _,v in ipairs(ranked) do
		if not previous or v.SR~=previous.SR or v.R~=previous.R or v.E~=previous.E then rank+=1 end
		v.Top.Value=rank<=3 and "#"..rank or "-"
		previous=v
	end
end
while true do update(); task.wait(2) end
