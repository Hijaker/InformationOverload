return {
    {name="Wait in Line",id="zealot_reduced_damage_from_ranged",event="incoming",value=function(e) return e.attack_type=="ranged" end},
    {name="Good Balance",id="zealot_reduced_damage_after_dodge",event="incoming",state_fields={'good_balance'},value=function(e) return e.state.good_balance end},
    {name="Hive City Brawler",id="broker_passive_dr_damage_tradeoff_on_stamina",event="incoming",state_fields={'brawler_dr'},unit="percentage_points",
        value=function(e) return e.state.brawler_dr and e.state.brawler_dr*100 end},
}
