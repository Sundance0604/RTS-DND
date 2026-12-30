#pragma once

#include "CoreMinimal.h"

class FSlateWindowElementList;
struct FGeometry;

/**
 * 配队界面的数据类型与接口定义。
 *
 * 从工程 Content/GameData 读取 nvn_rules.json 的规则数值
 * 以及 nvn_mock.json 的界面文案、配色和装备目录。
 * 本文件只声明界面需要的数据形状和替换点，不重新定义任何职业规则。
 */

/** 现行职业树可达的技能（38 项）。 */
struct FNvnSkill
{
	int32 Id = 0;
	FString Key;
	FString Name;
	FString Icon;
	FString Targeting;
	/** FRIEND / ENEMY / GROUND / SELF，决定提示里是否带距离。 */
	FString TargetClass;
	int32 Range = 0;
	FString CooldownText;
	FString ShortText;
	/** 由 Godot balance.gd hint() 导出的完整提示，供转写自测比对。 */
	FString Hint;
	int32 Uses = 0;
	bool bConcentration = false;
	bool bMovement = false;
	bool bArea = false;
	FString SaveKey;
	int32 SaveSpellLevel = -1;
};

struct FNvnBranch
{
	int32 Id = 0;
	FString Key;
	FString Name;
	FString Trait;
	TArray<int32> Skills;
};

struct FNvnCareer
{
	int32 Group = 0;
	int32 Role = 0;
	FString Key;
	FString Name;
	int32 Primary = 0;
	TArray<int32> Preset;
	int32 Hp = 0;
	int32 Ac = 0;
	int32 Weapon = 0;
	int32 BabNumerator = 0;
	TArray<int32> GoodSaves;
	TArray<FNvnBranch> Branches;
};

struct FNvnCharacter
{
	int32 Face = 0;
	int32 Group = 0;
	FString Callsign;
	FString Head;
	bool bMale = false;
	FString Portrait;
	int32 Career = 0;
	FString CareerName;
};

struct FNvnFeat
{
	int32 Id = 0;
	FString Key;
	FString Name;
	FString Hint;
};

struct FNvnBookRow
{
	int32 Row = 0;
	int32 Level = 0;
	TArray<int32> Skills;
};

/** 一名队员的构筑，字段与 Godot teams.gd 的 card 字典一一对应。 */
struct FNvnCard
{
	int32 Face = 0;
	int32 Level = 1;
	TArray<int32> Scores;
	TArray<int32> Skills;
	TArray<int32> Feats;
	TArray<int32> Book;
	int32 Branch = 0;
	int32 Race = 0;
	int32 Prey = 0;
	int32 Agent = 0;
	TMap<FString, FString> Equipment;
};

struct FNvnStats
{
	int32 Role = 0;
	int32 Level = 1;
	TArray<int32> Scores;
	TArray<int32> Mods;
	int32 ModMain = 0;
	int32 ModCon = 0;
	TArray<int32> Saves;
	int32 Grace = 0;
	int32 Hp = 0;
	int32 Ac = 0;
	int32 Bab = 0;
	int32 Bonus = 0;
	int32 AttackStat = 0;
	int32 Branch = -1;
	TArray<int32> Feats;
	int32 Crit = 20;
	TMap<int32, int32> Resists;
};

/** 规则快照中的静态数据。 */
struct FNvnRulesData
{
	TArray<FString> SkillKeys;
	TArray<FString> RoleKeys;
	TArray<FString> BranchKeys;
	TArray<FString> FeatKeys;
	TArray<FString> AbilityKeys;
	TArray<FString> SaveKeys;
	TArray<FString> DamageKeys;

	TArray<FString> RoleNames;
	TArray<FString> AbilityNames;
	TArray<FString> SaveNames;
	TArray<int32> SaveAbilities;
	TArray<FString> Races;
	TArray<FString> DamageNames;
	TArray<FString> Hotkeys;
	TArray<FString> GearSlots;

	int32 DefaultLevel = 5;
	int32 ScoreTotal = 74;
	int32 MinScore = 8;
	int32 MaxScore = 18;
	int32 MaxN = 8;
	int32 CritMultiplier = 2;

	TArray<FNvnCareer> Careers;
	TArray<FNvnFeat> Feats;
	TArray<FNvnBookRow> Book;
	TMap<int32, int32> Limits;
	TSet<int32> Concentration;
	TSet<int32> Movement;
	TSet<int32> Areas;
	TArray<FNvnSkill> Skills;
	TArray<FNvnCharacter> Characters;

	int32 RoleOfSkillKey(const FString& Key) const { return SkillKeys.IndexOfByKey(Key); }
	int32 RoleOfRoleKey(const FString& Key) const { return RoleKeys.IndexOfByKey(Key); }
	int32 RoleOfBranchKey(const FString& Key) const { return BranchKeys.IndexOfByKey(Key); }
	int32 RoleOfFeatKey(const FString& Key) const { return FeatKeys.IndexOfByKey(Key); }
	int32 RoleOfAbilityKey(const FString& Key) const { return AbilityKeys.IndexOfByKey(Key); }
	int32 RoleOfSaveKey(const FString& Key) const { return SaveKeys.IndexOfByKey(Key); }
	int32 RoleOfDamageKey(const FString& Key) const { return DamageKeys.IndexOfByKey(Key); }

	const FNvnSkill* FindSkill(int32 Id) const
	{
		for (const FNvnSkill& Skill : Skills)
		{
			if (Skill.Id == Id)
			{
				return &Skill;
			}
		}
		return nullptr;
	}

	const FNvnCareer* FindCareerByGroup(int32 Group) const
	{
		return Careers.IsValidIndex(Group) ? &Careers[Group] : nullptr;
	}

	const FNvnCareer* FindCareerByRole(int32 Role) const
	{
		for (const FNvnCareer& Career : Careers)
		{
			if (Career.Role == Role)
			{
				return &Career;
			}
		}
		return nullptr;
	}

	const FNvnBranch* FindBranch(int32 Id) const
	{
		for (const FNvnCareer& Career : Careers)
		{
			for (const FNvnBranch& Branch : Career.Branches)
			{
				if (Branch.Id == Id)
				{
					return &Branch;
				}
			}
		}
		return nullptr;
	}
};

/**
 * 职业规则接口。原型实现是 FNvnSnapshotRules（转写组合公式 + 快照校验）；
 * 战斗内核交付后由 K1 侧实现替换，界面不感知。
 */
class INvnDraftRules
{
public:
	virtual ~INvnDraftRules() = default;

	virtual int32 RoleOf(const FNvnCard& Card) const = 0;
	virtual int32 Modifier(int32 Score) const = 0;
	virtual int32 BabFor(int32 Role, int32 Level) const = 0;
	virtual int32 BaseSave(int32 Role, int32 Level, int32 Kind) const = 0;
	virtual int32 SaveDc(int32 Skill, int32 Level, int32 CastingMod) const = 0;
	virtual int32 MissileCount(int32 Level) const = 0;
	virtual int32 DirectCount(int32 Role, int32 Level) const = 0;
	virtual int32 CritThreshold(bool bTwoHanded, bool bImproved) const = 0;
	virtual FString CritInterval(int32 Low) const = 0;
	virtual bool Succeeds(int32 Die, int32 Bonus, int32 Dc) const = 0;
	virtual FNvnStats Stats(const FNvnCard& Card) const = 0;
	virtual TArray<int32> ActiveSkills(const FNvnCard& Card) const = 0;
	virtual bool LegalBuild(const FNvnCard& Card, int32 Role) const = 0;
	virtual bool ValidTeams(const TArray<TArray<FNvnCard>>& Teams) const = 0;
	virtual FString BuildHint(int32 Skill) const = 0;
	virtual FString SkillHint(int32 Skill, int32 Level, int32 MainMod) const = 0;
	virtual FString DescribeSkill(int32 Skill, int32 Level, int32 MainMod) const = 0;
	virtual int32 Spare(const FNvnCard& Card) const = 0;
};

/** 存档接口。原型实现写入独立工程的 Saved 目录，不接触 Godot 存档。 */
class INvnDraftStore
{
public:
	virtual ~INvnDraftStore() = default;

	virtual bool Save(const TArray<TArray<FNvnCard>>& Teams) = 0;
	virtual bool Load(TArray<TArray<FNvnCard>>& OutTeams) = 0;
};

/** 装备目录接口。原型实现读取 nvn_mock.json 的 gear.catalog。 */
class INvnGearCatalog
{
public:
	virtual ~INvnGearCatalog() = default;

	/** Body 为 "F" 或 "M"，Grip 为 HEAVY / STAFF / DUAL / SHIELD。 */
	virtual bool OptionsFor(const FString& Body, const FString& Grip, const FString& Slot, TArray<TPair<FString, FString>>& OutOptions) const = 0;
	virtual FString DefaultFor(const FString& Body, const FString& Grip, const FString& Slot) const = 0;
	virtual TArray<FString> SlotsFor(const FString& Body, const FString& Grip) const = 0;
};

/** 角色预览渲染接口。原型实现是程序化方块人偶，K1 接入真实骨骼网格后替换。 */
class INvnPreviewRenderer
{
public:
	virtual ~INvnPreviewRenderer() = default;

	/**
	 * 把预览画进给定的绘制列表。
	 * @param Yaw            当前朝向（弧度）
	 * @param bMale          体型
	 * @param ArmorIndex     护甲在当前列表中的序号，用于着色
	 * @param WeaponKind     0 无 / 1 双手 / 2 法杖 / 3 双持 / 4 剑盾
	 * @param bHelmet        是否佩戴头盔
	 */
	/**
	 * @param InOutLayer     绘制图层，逐个元素递增以保证画家算法顺序
	 * @param Origin         预览区域左上角（设计坐标 1440×810）
	 * @param Size           预览区域尺寸（设计坐标）
	 */
	virtual void DrawPreview(FSlateWindowElementList& Elements, const FGeometry& CanvasGeometry, int32& InOutLayer,
		const FVector2D& Origin, const FVector2D& Size, float Yaw, bool bMale, int32 ArmorIndex, int32 WeaponKind, bool bHelmet) const = 0;
};
