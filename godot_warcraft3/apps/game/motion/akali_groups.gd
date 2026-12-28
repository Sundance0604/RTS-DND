extends RefCounted
## Clip names from the local GLB. Rows use the same five hotkeys as the original preview.
const PAGES=[
	["阿卡丽   ·   双刃攻击",["Attack1","Attack2","Crit","Passive_Attack","Passive_Melee_Attack"],["普攻一","普攻二","暴击","强化攻击","近身追击"]],
	["阿卡丽   ·   技能",["Spell1_0","Spell2","Spell3","Spell4_Dash1","Spell4_Dash2"],["正面投掷","烟幕","后翻","一段突进","二段突进"]],
	["阿卡丽   ·   跳跃与追击",["Spell3_Jump","Spell3_Jump_to_Dash","Spell3_Dash_In","Spell3_Dash","Spell3_DashAttack"],["腾空","空中转向","起步","追击","追击斩"]],
	["阿卡丽   ·   移动",["Run_Base1","Run_Slow","Run_Fast1","Run_Fast2","Run_Fast3"],["奔跑","慢跑","疾跑一","疾跑二","疾跑三"]],
	["阿卡丽   ·   待机",["Idle1","Idle2","Idle3","Idle4","Passive_Idle"],["待机一","待机二","待机三","待机四","强化待机"]],
	["阿卡丽   ·   出场与死亡",["Recall","Respawn","Death","Channel_Wndup","Channel"],["回城","重生","死亡","引导起手","持续引导"]],
	["阿卡丽   ·   转向投掷",["Spell1_90","Spell1_-90","Spell1_180","Spell1_-180"],["转向 90°","转向 −90°","转向 180°","转向 −180°"]],
	["阿卡丽   ·   投掷收势",["Spell1_To_Idle","Spell1_To_Run","Spell1_to_Run_fast","Spell1_to_Attack1","Spell1_to_Attack2"],["回待机","接跑步","接疾跑","接普攻一","接普攻二"]],
	["阿卡丽   ·   强化步法",["Passive_Run_0","Passive_Run_45","Passive_Run_90","Passive_Run_-90"],["向前","斜向 45°","侧向 90°","侧向 −90°"]],
	["阿卡丽   ·   强化变向",["Passive_Run_135","Passive_Run_-135","Passive_Run_180","Passive"],["斜后 135°","斜后 −135°","后向 180°","进入强化"]],
	["阿卡丽   ·   强化收势",["Passive_Attack_to_idle","Passive_Attack_to_run","Passive_Attack_to_Run_Fast"],["回待机","接跑步","接疾跑"]],
	["阿卡丽   ·   普攻一收势",["Attack1_To_Idle","Attack1_to_Run_1","Attack1_to_Run_2","Attack1_to_Run_Fast_1","Attack1_to_Run_Fast_2"],["回待机","接跑步一","接跑步二","接疾跑一","接疾跑二"]],
	["阿卡丽   ·   普攻二收势",["Attack2_To_Idle","Attack2_to_Run_1","Attack2_to_Run_2","Attack2_to_Run_Fast"],["回待机","接跑步一","接跑步二","接疾跑"]],
	["阿卡丽   ·   腾空收势",["Spell3_Jump_Attack","Spell3_Jump_Attack_to_idle","Spell3_Dashattack_In_Idle","Spell3_To_Idle","Spell3_To_Run"],["腾空攻击","腾空回身","追击回身","回待机","接跑步"]],
	["阿卡丽   ·   追击转强化",["Spell3_To_Idle_Passive","Spell3_To_Run_Passive","akali_base_spell3_to_passive_run_135_-135_180_-180"],["强化待机","强化跑步","强化转身"]],
	["阿卡丽   ·   突进收势",["Spell4_To_Dash","Spell4_Dash1_to_idle","Spell4_Dash1_to_run","Spell4_Dash1_to_run_Fast","Spell4_Dash1_Hit"],["起步","回待机","接跑步","接疾跑","命中"]],
	["阿卡丽   ·   突进命中",["Spell4_Dash1_Hit_to_Idle","Spell4_Dash1_Hit_to_run","Spell4_Dash1_Hit_to_Idle_Passive","Spell4_Dash1_Hit_to_Run_passive"],["回待机","接跑步","强化待机","强化跑步"]],
	["阿卡丽   ·   二段收势",["Spell4_Dash2_to_Idle","Spell4_Dash2_to_Run","Spell4_Dash2_to_Run_Passive","Spell4_Dash1_to_idle_Passive","Spell4_Dash1_to_Run_Passive"],["回待机","接跑步","接强化跑","一段回强化","一段接强化跑"]],
	["阿卡丽   ·   步态切换",["Run_base_variant1","Run_Homeguard","Idle_In1","Idle_In2"],["跑步变体","加速奔跑","入待机一","入待机二"]],
	["阿卡丽   ·   表情",["Dance","Laugh","Taunt_Start","Taunt_loop"],["舞蹈","大笑","嘲讽起手","嘲讽循环"]],
	["阿卡丽   ·   玩笑",["Joke_Start","Joke_Loop"],["玩笑起手","玩笑循环"]]
]
