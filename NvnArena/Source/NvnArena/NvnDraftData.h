#pragma once

#include "CoreMinimal.h"
#include "NvnDraftTypes.h"

class FJsonObject;

/**
 * 规则快照适配层。
 *
 * 数值全部读自 nvn_rules.json；本类只转写 Godot 规则脚本里的组合公式
 * （ability_rules.gd / career_rules.gd / teams.gd / damage.gd 中与配队页相关的部分），
 * 并用快照里的样本逐项自测。正式规则仍以 K1 交付为准。
 */
class FNvnSnapshotRules : public INvnDraftRules
{
public:
	/** 读取规则快照。失败时返回 false 并给出原因。 */
	bool Load(const FString& Path, FString& OutError);

	const FNvnRulesData& Data() const { return Rules; }

	/** 按 Godot teams.gd 的 defaults(n, true) 生成默认阵容。 */
	TArray<TArray<FNvnCard>> Defaults(int32 N) const;

	/** 按 Godot teams.gd 的 career_member(face) 生成默认构筑。 */
	FNvnCard CareerMember(int32 Face) const;

	/**
	 * 用快照里的样本校验转写结果。
	 * @return 全部通过时返回 true
	 */
	bool SelfTest(TArray<FString>& OutFailures, int32& OutChecks, TArray<FString>* OutSkipped = nullptr) const;

	// ---- INvnDraftRules -------------------------------------------------
	virtual int32 RoleOf(const FNvnCard& Card) const override;
	virtual int32 Modifier(int32 Score) const override;
	virtual int32 BabFor(int32 Role, int32 Level) const override;
	virtual int32 BaseSave(int32 Role, int32 Level, int32 Kind) const override;
	virtual int32 SaveDc(int32 Skill, int32 Level, int32 CastingMod) const override;
	virtual int32 MissileCount(int32 Level) const override;
	virtual int32 DirectCount(int32 Role, int32 Level) const override;
	virtual int32 CritThreshold(bool bTwoHanded, bool bImproved) const override;
	virtual FString CritInterval(int32 Low) const override;
	virtual bool Succeeds(int32 Die, int32 Bonus, int32 Dc) const override;
	virtual FNvnStats Stats(const FNvnCard& Card) const override;
	virtual TArray<int32> ActiveSkills(const FNvnCard& Card) const override;
	virtual bool LegalBuild(const FNvnCard& Card, int32 Role) const override;
	virtual bool ValidTeams(const TArray<TArray<FNvnCard>>& Teams) const override;
	virtual FString BuildHint(int32 Skill) const override;
	virtual FString SkillHint(int32 Skill, int32 Level, int32 MainMod) const override;
	virtual FString DescribeSkill(int32 Skill, int32 Level, int32 MainMod) const override;
	virtual int32 Spare(const FNvnCard& Card) const override;

private:
	int32 SaveKindOf(int32 Skill) const;

	FNvnRulesData Rules;
	TSharedPtr<FJsonObject> Root;

	int32 MageRole = 1;
	int32 PaladinRole = 4;
	int32 RogueRole = 2;
	int32 RangerRole = 5;

	int32 HeavyBranch = 0;
	int32 MutantBranch = 1;

	int32 ImprovedFeat = 0;
	int32 ToughFeat = 1;
	int32 MobileFeat = 2;
	int32 FortitudeFeat = 3;
	int32 FireWardFeat = 6;
	int32 ColdWardFeat = 7;

	int32 StrAbility = 0;
	int32 DexAbility = 1;
	int32 ConAbility = 2;
	int32 ChaAbility = 5;

	int32 MagicSkill = 12;

	int32 PoisonDamage = 7;
	int32 FireDamage = 3;
	int32 ColdDamage = 4;
};
