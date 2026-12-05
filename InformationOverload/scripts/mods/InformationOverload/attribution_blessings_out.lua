return {
    {name="Skullcrusher",blessing="Skullcrusher",event="enemy_target",value=function(e)
        if e.skullcrusher~=nil then return e.skullcrusher>0,nil,true,e.skullcrusher end
    end},
}
