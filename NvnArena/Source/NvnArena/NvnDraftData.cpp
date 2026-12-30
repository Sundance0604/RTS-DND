#include "NvnDraftData.h"

#include "Dom/JsonObject.h"
#include "Dom/JsonValue.h"
#include "Misc/FileHelper.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

namespace NvnJson
{
	static TArray<TSharedPtr<FJsonValue>> Array(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		const TArray<TSharedPtr<FJsonValue>>* Out = nullptr;
		if (Obj.IsValid() && Obj->TryGetArrayField(Field, Out) && Out)
		{
			return *Out;
		}
		return {};
	}

	static TArray<FString> Strings(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		TArray<FString> Out;
		for (const TSharedPtr<FJsonValue>& Value : Array(Obj, Field))
		{
			FString Text;
			if (Value.IsValid() && Value->TryGetString(Text))
			{
				Out.Add(Text);
			}
		}
		return Out;
	}

	static TArray<int32> Ints(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		TArray<int32> Out;
		for (const TSharedPtr<FJsonValue>& Value : Array(Obj, Field))
		{
			double Number = 0.0;
			if (Value.IsValid() && Value->TryGetNumber(Number))
			{
				Out.Add(FMath::RoundToInt(Number));
			}
		}
		return Out;
	}

	static TArray<int32> SkillIds(const FNvnRulesData& Data, const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		TArray<int32> Out;
		for (const FString& Key : Strings(Obj, Field))
		{
			const int32 Id = Data.RoleOfSkillKey(Key);
			if (Id >= 0)
			{
				Out.Add(Id);
			}
		}
		return Out;
	}

	static int32 Int(const TSharedPtr<FJsonObject>& Obj, const FString& Field, int32 Default = 0)
	{
		double Number = 0.0;
		return (Obj.IsValid() && Obj->TryGetNumberField(Field, Number)) ? FMath::RoundToInt(Number) : Default;
	}

	static FString Str(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		FString Text;
		return (Obj.IsValid() && Obj->TryGetStringField(Field, Text)) ? Text : FString();
	}

	static bool Bool(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		bool bValue = false;
		return Obj.IsValid() && Obj->TryGetBoolField(Field, bValue) && bValue;
	}
}

bool FNvnSnapshotRules::Load(const FString& Path, FString& OutError)
{
	FString Text;
	if (!FFileHelper::LoadFileToString(Text, *Path))
	{
		OutError = FString::Printf(TEXT("无法读取规则快照：%s"), *Path);
		return false;
	}

	TSharedRef<TJsonReader<>> Reader = TJsonReaderFactory<>::Create(Text);
	if (!FJsonSerializer::Deserialize(Reader, Root) || !Root.IsValid())
	{
		OutError = TEXT("规则快照不是合法 JSON");
		return false;
	}

	const TSharedPtr<FJsonObject> Enums = Root->GetObjectField(TEXT("enums"));
	Rules.SkillKeys = NvnJson::Strings(Enums, TEXT("skill_keys"));
	Rules.RoleKeys = NvnJson::Strings(Enums, TEXT("role_keys"));
	Rules.BranchKeys = NvnJson::Strings(Enums, TEXT("branch_keys"));
	Rules.FeatKeys = NvnJson::Strings(Enums, TEXT("feat_keys"));
	Rules.AbilityKeys = NvnJson::Strings(Enums, TEXT("ability_keys"));
	Rules.SaveKeys = NvnJson::Strings(Enums, TEXT("save_keys"));
	Rules.DamageKeys = NvnJson::Strings(Enums, TEXT("damage_keys"));

	if (Rules.SkillKeys.Num() == 0 || Rules.RoleKeys.Num() == 0 || Rules.AbilityKeys.Num() == 0)
	{
		OutError = TEXT("规则快照缺少枚举表");
		return false;
	}

	const TSharedPtr<FJsonObject> Constants = Root->GetObjectField(TEXT("constants"));
	Rules.RoleNames = NvnJson::Strings(Constants, TEXT("roles"));
	Rules.AbilityNames = NvnJson::Strings(Constants, TEXT("ability_names"));
	Rules.SaveNames = NvnJson::Strings(Constants, TEXT("save_names"));
	Rules.Races = NvnJson::Strings(Constants, TEXT("races"));
	Rules.DamageNames = NvnJson::Strings(Constants, TEXT("damage_names"));
	Rules.Hotkeys = NvnJson::Strings(Constants, TEXT("hotkeys"));
	Rules.GearSlots = NvnJson::Strings(Constants, TEXT("gear_slots"));
	Rules.DefaultLevel = NvnJson::Int(Constants, TEXT("default_level"), 5);
	Rules.ScoreTotal = NvnJson::Int(Constants, TEXT("score_total"), 74);
	Rules.MinScore = NvnJson::Int(Constants, TEXT("min_score"), 8);
	Rules.MaxScore = NvnJson::Int(Constants, TEXT("max_score"), 18);
	Rules.MaxN = NvnJson::Int(Constants, TEXT("max_n"), 8);
	Rules.CritMultiplier = NvnJson::Int(Constants, TEXT("crit_multiplier"), 2);
	for (const FString& Key : NvnJson::Strings(Constants, TEXT("save_abilities")))
	{
		Rules.SaveAbilities.Add(Rules.RoleOfAbilityKey(Key));
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Constants, TEXT("careers")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnCareer Career;
		Career.Group = NvnJson::Int(Obj, TEXT("group"));
		Career.Role = NvnJson::Int(Obj, TEXT("role"));
		Career.Key = NvnJson::Str(Obj, TEXT("key"));
		Career.Name = NvnJson::Str(Obj, TEXT("name"));
		Career.Primary = NvnJson::Int(Obj, TEXT("primary"));
		Career.Preset = NvnJson::Ints(Obj, TEXT("preset"));
		Career.Hp = NvnJson::Int(Obj, TEXT("hp"));
		Career.Ac = NvnJson::Int(Obj, TEXT("ac"));
		Career.Weapon = NvnJson::Int(Obj, TEXT("weapon"));
		Career.BabNumerator = NvnJson::Int(Obj, TEXT("bab_numerator"));
		for (const FString& Key : NvnJson::Strings(Obj, TEXT("good_saves")))
		{
			Career.GoodSaves.Add(Rules.RoleOfSaveKey(Key));
		}
		for (const TSharedPtr<FJsonValue>& BranchValue : NvnJson::Array(Obj, TEXT("branches")))
		{
			const TSharedPtr<FJsonObject> BranchObj = BranchValue->AsObject();
			FNvnBranch Branch;
			Branch.Id = NvnJson::Int(BranchObj, TEXT("id"));
			Branch.Key = NvnJson::Str(BranchObj, TEXT("key"));
			Branch.Name = NvnJson::Str(BranchObj, TEXT("name"));
			Branch.Trait = NvnJson::Str(BranchObj, TEXT("trait"));
			Branch.Skills = NvnJson::SkillIds(Rules, BranchObj, TEXT("skills"));
			Career.Branches.Add(Branch);
		}
		Rules.Careers.Add(Career);
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Constants, TEXT("feats")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnFeat Feat;
		Feat.Id = NvnJson::Int(Obj, TEXT("id"));
		Feat.Key = NvnJson::Str(Obj, TEXT("key"));
		Feat.Name = NvnJson::Str(Obj, TEXT("name"));
		Feat.Hint = NvnJson::Str(Obj, TEXT("hint"));
		Rules.Feats.Add(Feat);
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Constants, TEXT("book")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnBookRow Row;
		Row.Row = NvnJson::Int(Obj, TEXT("row"));
		Row.Level = NvnJson::Int(Obj, TEXT("level"));
		Row.Skills = NvnJson::SkillIds(Rules, Obj, TEXT("skills"));
		Rules.Book.Add(Row);
	}

	if (const TSharedPtr<FJsonObject> Limits = Constants->GetObjectField(TEXT("limits")))
	{
		for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Limits->Values)
		{
			const int32 Id = Rules.RoleOfSkillKey(Pair.Key);
			if (Id >= 0 && Pair.Value.IsValid())
			{
				Rules.Limits.Add(Id, FMath::RoundToInt(Pair.Value->AsNumber()));
			}
		}
	}

	for (const FString& Key : NvnJson::Strings(Constants, TEXT("concentration")))
	{
		Rules.Concentration.Add(Rules.RoleOfSkillKey(Key));
	}
	for (const FString& Key : NvnJson::Strings(Constants, TEXT("movement")))
	{
		Rules.Movement.Add(Rules.RoleOfSkillKey(Key));
	}
	for (const FString& Key : NvnJson::Strings(Constants, TEXT("areas")))
	{
		Rules.Areas.Add(Rules.RoleOfSkillKey(Key));
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Root, TEXT("skills")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnSkill Skill;
		Skill.Id = NvnJson::Int(Obj, TEXT("id"));
		Skill.Key = NvnJson::Str(Obj, TEXT("key"));
		Skill.Name = NvnJson::Str(Obj, TEXT("name"));
		Skill.Icon = NvnJson::Str(Obj, TEXT("icon"));
		Skill.Targeting = NvnJson::Str(Obj, TEXT("targeting"));
		Skill.TargetClass = NvnJson::Str(Obj, TEXT("target_class"));
		Skill.Range = NvnJson::Int(Obj, TEXT("range"));
		Skill.CooldownText = NvnJson::Str(Obj, TEXT("cooldown_text"));
		Skill.ShortText = NvnJson::Str(Obj, TEXT("short"));
		Skill.Hint = NvnJson::Str(Obj, TEXT("hint"));
		Skill.Uses = NvnJson::Int(Obj, TEXT("uses"));
		Skill.bConcentration = NvnJson::Bool(Obj, TEXT("concentration"));
		Skill.bMovement = NvnJson::Bool(Obj, TEXT("movement"));
		Skill.bArea = NvnJson::Bool(Obj, TEXT("area"));
		Skill.SaveKey = NvnJson::Str(Obj, TEXT("save"));
		Skill.SaveSpellLevel = NvnJson::Int(Obj, TEXT("save_spell_level"), -1);
		Rules.Skills.Add(Skill);
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Root, TEXT("characters")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnCharacter Character;
		Character.Face = NvnJson::Int(Obj, TEXT("face"));
		Character.Group = NvnJson::Int(Obj, TEXT("group"));
		Character.Callsign = NvnJson::Str(Obj, TEXT("callsign"));
		Character.Head = NvnJson::Str(Obj, TEXT("head"));
		Character.bMale = NvnJson::Bool(Obj, TEXT("male"));
		Character.Portrait = NvnJson::Str(Obj, TEXT("portrait"));
		Character.Career = NvnJson::Int(Obj, TEXT("career"));
		Character.CareerName = NvnJson::Str(Obj, TEXT("career_name"));
		Rules.Characters.Add(Character);
	}

	MageRole = Rules.RoleOfRoleKey(TEXT("MAGE"));
	PaladinRole = Rules.RoleOfRoleKey(TEXT("PALADIN"));
	RogueRole = Rules.RoleOfRoleKey(TEXT("ROGUE"));
	RangerRole = Rules.RoleOfRoleKey(TEXT("RANGER"));
	HeavyBranch = Rules.RoleOfBranchKey(TEXT("HEAVY"));
	MutantBranch = Rules.RoleOfBranchKey(TEXT("MUTANT"));
	ImprovedFeat = Rules.RoleOfFeatKey(TEXT("IMPROVED"));
	ToughFeat = Rules.RoleOfFeatKey(TEXT("TOUGH"));
	MobileFeat = Rules.RoleOfFeatKey(TEXT("MOBILE"));
	FortitudeFeat = Rules.RoleOfFeatKey(TEXT("FORTITUDE"));
	FireWardFeat = Rules.RoleOfFeatKey(TEXT("FIRE_WARD"));
	ColdWardFeat = Rules.RoleOfFeatKey(TEXT("COLD_WARD"));
	StrAbility = Rules.RoleOfAbilityKey(TEXT("STR"));
	DexAbility = Rules.RoleOfAbilityKey(TEXT("DEX"));
	ConAbility = Rules.RoleOfAbilityKey(TEXT("CON"));
	ChaAbility = Rules.RoleOfAbilityKey(TEXT("CHA"));
	MagicSkill = Rules.RoleOfSkillKey(TEXT("MAGIC"));
	PoisonDamage = Rules.RoleOfDamageKey(TEXT("POISON"));
	FireDamage = Rules.RoleOfDamageKey(TEXT("FIRE"));
	ColdDamage = Rules.RoleOfDamageKey(TEXT("COLD"));

	if (Rules.Careers.Num() != 4 || Rules.Skills.Num() == 0 || Rules.Characters.Num() != 16)
	{
		OutError = FString::Printf(TEXT("规则快照内容不完整：职业 %d，技能 %d，形象 %d"),
			Rules.Careers.Num(), Rules.Skills.Num(), Rules.Characters.Num());
		return false;
	}
	if (MageRole < 0 || PaladinRole < 0 || RogueRole < 0 || RangerRole < 0 || MagicSkill < 0 || ChaAbility < 0)
	{
		OutError = TEXT("规则快照的枚举键不完整");
		return false;
	}
	return true;
}

FNvnCard FNvnSnapshotRules::CareerMember(int32 Face) const
{
	FNvnCard Card;
	Card.Face = Face;
	Card.Level = Rules.DefaultLevel;
	const int32 Group = FMath::Clamp(Face / 4, 0, Rules.Careers.Num() - 1);
	const FNvnCareer& Career = Rules.Careers[Group];
	Card.Scores = Career.Preset;
	Card.Branch = Career.Branches.Num() > 0 ? Career.Branches[0].Id : 0;
	Card.Skills = Career.Branches.Num() > 0 ? Career.Branches[0].Skills : TArray<int32>();
	Card.Feats = { ImprovedFeat, ToughFeat, MobileFeat };
	Card.Book = { 1, 2, 0, 1 };
	Card.Race = 0;
	Card.Prey = 0;
	Card.Agent = StrAbility;
	return Card;
}

TArray<TArray<FNvnCard>> FNvnSnapshotRules::Defaults(int32 N) const
{
	TArray<TArray<FNvnCard>> Teams;
	Teams.SetNum(2);
	for (int32 Side = 0; Side < 2; ++Side)
	{
		for (int32 i = 0; i < N; ++i)
		{
			const int32 Face = (i % 3) * 4 + ((i / 3 + Side) % 4);
			Teams[Side].Add(CareerMember(Face));
		}
	}
	return Teams;
}

int32 FNvnSnapshotRules::RoleOf(const FNvnCard& Card) const
{
	const int32 Group = FMath::Clamp(Card.Face / 4, 0, Rules.Careers.Num() - 1);
	return Rules.Careers[Group].Role;
}

int32 FNvnSnapshotRules::Modifier(int32 Score) const
{
	return FMath::FloorToInt((Score - 10) / 2.0f);
}

int32 FNvnSnapshotRules::BabFor(int32 Role, int32 Level) const
{
	const FNvnCareer* Career = Rules.FindCareerByRole(Role);
	const int32 Numerator = Career ? Career->BabNumerator : 0;
	return FMath::FloorToInt(Level * Numerator / 4.0f);
}

int32 FNvnSnapshotRules::BaseSave(int32 Role, int32 Level, int32 Kind) const
{
	const FNvnCareer* Career = Rules.FindCareerByRole(Role);
	const bool bGood = Career && Career->GoodSaves.Contains(Kind);
	return bGood ? 2 + FMath::FloorToInt(Level / 2.0f) : FMath::FloorToInt(Level / 3.0f);
}

int32 FNvnSnapshotRules::SaveDc(int32 Skill, int32 Level, int32 CastingMod) const
{
	const FNvnSkill* Entry = Rules.FindSkill(Skill);
	const int32 SpellLevel = (Entry && Entry->SaveSpellLevel >= 0) ? Entry->SaveSpellLevel : FMath::FloorToInt(Level / 2.0f);
	return 10 + SpellLevel + CastingMod;
}

int32 FNvnSnapshotRules::MissileCount(int32 Level) const
{
	return FMath::Min(5, 1 + FMath::FloorToInt((Level - 1) / 2.0f));
}

int32 FNvnSnapshotRules::DirectCount(int32 Role, int32 Level) const
{
	if (Role == MageRole)
	{
		return 2 + (Level >= 3 ? 1 : 0) + (Level >= 5 ? 1 : 0);
	}
	return 2 * (Level >= 3 ? 1 : 0) + 2 * (Level >= 5 ? 1 : 0);
}

int32 FNvnSnapshotRules::CritThreshold(bool bTwoHanded, bool bImproved) const
{
	return 20 - (bTwoHanded ? 1 : 0) - (bImproved ? 1 : 0);
}

FString FNvnSnapshotRules::CritInterval(int32 Low) const
{
	return Low < 20 ? FString::Printf(TEXT("%d\u201320"), Low) : TEXT("20");
}

bool FNvnSnapshotRules::Succeeds(int32 Die, int32 Bonus, int32 Dc) const
{
	return Die == 20 || (Die != 1 && Die + Bonus >= Dc);
}

int32 FNvnSnapshotRules::SaveKindOf(int32 Skill) const
{
	const FNvnSkill* Entry = Rules.FindSkill(Skill);
	return Entry ? Rules.RoleOfSaveKey(Entry->SaveKey) : INDEX_NONE;
}

FNvnStats FNvnSnapshotRules::Stats(const FNvnCard& Card) const
{
	const int32 Role = RoleOf(Card);
	const FNvnCareer* Career = Rules.FindCareerByRole(Role);

	FNvnStats Result;
	Result.Role = Role;
	Result.Level = Card.Level;
	Result.Scores = Card.Scores;
	for (int32 Score : Card.Scores)
	{
		Result.Mods.Add(Modifier(Score));
	}

	auto ModAt = [&Result](int32 Index) -> int32
	{
		return Result.Mods.IsValidIndex(Index) ? Result.Mods[Index] : 0;
	};

	const int32 Main = Career ? Career->Primary : 0;
	Result.ModMain = ModAt(Main);
	Result.ModCon = ModAt(ConAbility);
	Result.Bab = BabFor(Role, Card.Level);
	Result.Grace = (Role == PaladinRole) ? FMath::Max(0, ModAt(ChaAbility)) : 0;

	for (int32 Kind = 0; Kind < 3; ++Kind)
	{
		const int32 Ability = Rules.SaveAbilities.IsValidIndex(Kind) ? Rules.SaveAbilities[Kind] : Kind;
		Result.Saves.Add(BaseSave(Role, Card.Level, Kind) + ModAt(Ability) + Result.Grace);
	}

	const int32 PresetDex = (Career && Career->Preset.IsValidIndex(DexAbility)) ? Career->Preset[DexAbility] : 10;
	const int32 Armor = (Career ? Career->Ac : 0) - Modifier(PresetDex);
	const int32 AttackStat = (Role == RogueRole || Role == MageRole || Role == RangerRole) ? DexAbility : StrAbility;

	Result.Hp = (Career ? Career->Hp : 0) + 8 * (Result.ModCon - 2);
	Result.Ac = Armor + ModAt(DexAbility);
	Result.Bonus = Result.Bab + ModAt(AttackStat);
	Result.AttackStat = AttackStat;
	Result.Branch = (Card.Level >= 2) ? Card.Branch : -1;

	const int32 FeatCount = Card.Level / 2;
	for (int32 i = 0; i < FeatCount && i < Card.Feats.Num(); ++i)
	{
		Result.Feats.Add(Card.Feats[i]);
	}

	Result.Crit = CritThreshold(Result.Branch == HeavyBranch, Result.Feats.Contains(ImprovedFeat));
	if (Result.Branch == MutantBranch)
	{
		Result.Resists.Add(PoisonDamage, 50);
	}
	if (Result.Feats.Contains(FireWardFeat))
	{
		Result.Resists.Add(FireDamage, 25);
	}
	if (Result.Feats.Contains(ColdWardFeat))
	{
		Result.Resists.Add(ColdDamage, 25);
	}
	for (int32 i = 0; i < 3 && i < Result.Saves.Num(); ++i)
	{
		if (Result.Feats.Contains(FortitudeFeat + i))
		{
			Result.Saves[i] += 2;
		}
	}
	if (Result.Feats.Contains(ToughFeat))
	{
		Result.Hp += 2 * Card.Level;
	}
	return Result;
}

TArray<int32> FNvnSnapshotRules::ActiveSkills(const FNvnCard& Card) const
{
	const int32 Role = RoleOf(Card);
	TArray<int32> Result;
	const int32 Count = DirectCount(Role, Card.Level);
	for (int32 i = 0; i < Count && i < Card.Skills.Num(); ++i)
	{
		Result.Add(Card.Skills[i]);
	}
	if (Role == MageRole)
	{
		for (int32 i = 0; i < Rules.Book.Num(); ++i)
		{
			const FNvnBookRow& Row = Rules.Book[i];
			if (Card.Level >= Row.Level && Card.Book.IsValidIndex(i) && Row.Skills.IsValidIndex(Card.Book[i]))
			{
				Result.Add(Row.Skills[Card.Book[i]]);
			}
		}
	}
	return Result;
}

bool FNvnSnapshotRules::LegalBuild(const FNvnCard& Card, int32 Role) const
{
	const FNvnCareer* Career = Rules.FindCareerByRole(Role);
	if (!Career)
	{
		return false;
	}
	const FNvnBranch* Branch = nullptr;
	for (const FNvnBranch& Candidate : Career->Branches)
	{
		if (Candidate.Id == Card.Branch)
		{
			Branch = &Candidate;
			break;
		}
	}
	if (!Branch)
	{
		return false;
	}
	if (Card.Skills != Branch->Skills)
	{
		return false;
	}
	if (Card.Feats.Num() != 3)
	{
		return false;
	}
	for (int32 Feat : Card.Feats)
	{
		if (Feat < 0 || Feat >= Rules.Feats.Num() || Card.Feats.FilterByPredicate([Feat](int32 Other) { return Other == Feat; }).Num() > 1)
		{
			return false;
		}
	}
	if (Card.Book.Num() != 4)
	{
		return false;
	}
	for (int32 Column : Card.Book)
	{
		if (Column < 0 || Column >= 4)
		{
			return false;
		}
	}
	if (Card.Race < 0 || Card.Race >= Rules.Races.Num() || Card.Prey < 0 || Card.Prey >= Rules.Races.Num())
	{
		return false;
	}
	return Card.Agent == StrAbility || Card.Agent == DexAbility || Card.Agent == ConAbility;
}

bool FNvnSnapshotRules::ValidTeams(const TArray<TArray<FNvnCard>>& Teams) const
{
	if (Teams.Num() != 2)
	{
		return false;
	}
	for (const TArray<FNvnCard>& Team : Teams)
	{
		if (Team.Num() == 0 || Team.Num() > Rules.MaxN)
		{
			return false;
		}
		for (const FNvnCard& Card : Team)
		{
			if (Card.Face < 0 || Card.Face >= Rules.Characters.Num())
			{
				return false;
			}
			if (Card.Scores.Num() != 6 || Card.Skills.Num() == 0)
			{
				return false;
			}
			if (Card.Level < 1 || Card.Level > 6)
			{
				return false;
			}
			for (const TPair<FString, FString>& Pair : Card.Equipment)
			{
				if (!Rules.GearSlots.Contains(Pair.Key) || Pair.Value.Len() > 180)
				{
					return false;
				}
			}
			int32 Total = 0;
			for (int32 Score : Card.Scores)
			{
				if (Score < Rules.MinScore || Score > Rules.MaxScore)
				{
					return false;
				}
				Total += Score;
			}
			if (Total != Rules.ScoreTotal)
			{
				return false;
			}
			if (!LegalBuild(Card, RoleOf(Card)))
			{
				return false;
			}
		}
	}
	return Teams[0].Num() == Teams[1].Num();
}

FString FNvnSnapshotRules::BuildHint(int32 Skill) const
{
	const FNvnSkill* Entry = Rules.FindSkill(Skill);
	if (!Entry)
	{
		return FString();
	}
	FString Distance;
	if (Entry->TargetClass != TEXT("SELF"))
	{
		Distance = FString::Printf(TEXT(" %d"), Entry->Range);
	}
	return Entry->Targeting + Distance + TEXT("  \u00B7  ") + Entry->ShortText
		+ TEXT("  \u00B7  冷却 ") + Entry->CooldownText + TEXT(" 秒");
}

FString FNvnSnapshotRules::SkillHint(int32 Skill, int32 Level, int32 MainMod) const
{
	FString Extra;
	const int32 Kind = SaveKindOf(Skill);
	if (Kind >= 0 && Rules.SaveNames.IsValidIndex(Kind))
	{
		Extra = FString::Printf(TEXT("  \u00B7  %s DC %d"), *Rules.SaveNames[Kind], SaveDc(Skill, Level, MainMod));
	}
	else if (Skill == MagicSkill)
	{
		Extra = FString::Printf(TEXT("  \u00B7  %d 枚"), MissileCount(Level));
	}
	return BuildHint(Skill) + Extra;
}

FString FNvnSnapshotRules::DescribeSkill(int32 Skill, int32 Level, int32 MainMod) const
{
	FString Text = SkillHint(Skill, Level, MainMod) + TEXT("  \u00B7  ");
	Text += Rules.Limits.Contains(Skill)
		? FString::Printf(TEXT("每战 %d 次"), Rules.Limits.FindRef(Skill))
		: TEXT("不限次");
	if (Rules.Concentration.Contains(Skill))
	{
		Text += TEXT("  \u25C6专注");
	}
	return Text;
}

int32 FNvnSnapshotRules::Spare(const FNvnCard& Card) const
{
	int32 Free = Rules.ScoreTotal;
	for (int32 Score : Card.Scores)
	{
		Free -= Score;
	}
	return Free;
}

bool FNvnSnapshotRules::SelfTest(TArray<FString>& OutFailures, int32& OutChecks, TArray<FString>* OutSkipped) const
{
	if (!Root.IsValid())
	{
		OutFailures.Add(TEXT("规则快照未加载"));
		return false;
	}

	auto Check = [&OutFailures, &OutChecks](bool bOk, const FString& What)
	{
		++OutChecks;
		if (!bOk)
		{
			OutFailures.Add(What);
		}
	};

	// ---- 默认构筑 ------------------------------------------------------
	const TSharedPtr<FJsonObject> Builds = Root->GetObjectField(TEXT("builds"));
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Builds, TEXT("defaults")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Face = NvnJson::Int(Obj, TEXT("face"));
		const FNvnCard Card = CareerMember(Face);
		Check(Card.Branch == NvnJson::Int(Obj, TEXT("branch")), FString::Printf(TEXT("默认分支 face=%d"), Face));
		Check(Card.Level == NvnJson::Int(Obj, TEXT("level")), FString::Printf(TEXT("默认等级 face=%d"), Face));
		Check(Card.Scores == NvnJson::Ints(Obj, TEXT("scores")), FString::Printf(TEXT("默认属性 face=%d"), Face));
		Check(Card.Feats == NvnJson::Ints(Obj, TEXT("feats")), FString::Printf(TEXT("默认专长 face=%d"), Face));
		Check(Card.Book == NvnJson::Ints(Obj, TEXT("book")), FString::Printf(TEXT("默认法术 face=%d"), Face));
		Check(Card.Race == NvnJson::Int(Obj, TEXT("race")) && Card.Prey == NvnJson::Int(Obj, TEXT("prey"))
			&& Card.Agent == NvnJson::Int(Obj, TEXT("agent")), FString::Printf(TEXT("默认种族/宿敌/突变 face=%d"), Face));
		TArray<int32> ExpectSkills;
		for (const FString& Key : NvnJson::Strings(Obj, TEXT("skills")))
		{
			ExpectSkills.Add(Rules.RoleOfSkillKey(Key));
		}
		Check(Card.Skills == ExpectSkills, FString::Printf(TEXT("默认技能 face=%d"), Face));
	}

	// ---- 构筑样本 ------------------------------------------------------
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Builds, TEXT("samples")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		FNvnCard Card;
		Card.Face = NvnJson::Int(Obj, TEXT("face"));
		Card.Level = NvnJson::Int(Obj, TEXT("level"));
		Card.Scores = NvnJson::Ints(Obj, TEXT("scores"));
		Card.Feats = NvnJson::Ints(Obj, TEXT("feats"));
		Card.Book = NvnJson::Ints(Obj, TEXT("book"));
		Card.Branch = NvnJson::Int(Obj, TEXT("branch"));
		Card.Race = NvnJson::Int(Obj, TEXT("race"));
		Card.Prey = NvnJson::Int(Obj, TEXT("prey"));
		Card.Agent = NvnJson::Int(Obj, TEXT("agent"));
		if (const FNvnBranch* Branch = Rules.FindBranch(Card.Branch))
		{
			Card.Skills = Branch->Skills;
		}

		const FString Tag = FString::Printf(TEXT("样本 face=%d branch=%d level=%d variant=%d"),
			Card.Face, Card.Branch, Card.Level, NvnJson::Int(Obj, TEXT("variant")));

		Check(DirectCount(RoleOf(Card), Card.Level) == NvnJson::Int(Obj, TEXT("direct_count")), Tag + TEXT(" direct_count"));
		Check(Spare(Card) == NvnJson::Int(Obj, TEXT("spare")), Tag + TEXT(" spare"));

		const TSharedPtr<FJsonObject> Expected = Obj->GetObjectField(TEXT("stats"));
		const FNvnStats Actual = Stats(Card);
		Check(Actual.Role == NvnJson::Int(Expected, TEXT("role")), Tag + TEXT(" role"));
		Check(Actual.Level == NvnJson::Int(Expected, TEXT("level")), Tag + TEXT(" level"));
		Check(Actual.Scores == NvnJson::Ints(Expected, TEXT("scores")), Tag + TEXT(" scores"));
		Check(Actual.Mods == NvnJson::Ints(Expected, TEXT("mods")), Tag + TEXT(" mods"));
		Check(Actual.ModMain == NvnJson::Int(Expected, TEXT("mod_main")), Tag + TEXT(" mod_main"));
		Check(Actual.ModCon == NvnJson::Int(Expected, TEXT("mod_con")), Tag + TEXT(" mod_con"));
		Check(Actual.Saves == NvnJson::Ints(Expected, TEXT("saves")), Tag + TEXT(" saves"));
		Check(Actual.Grace == NvnJson::Int(Expected, TEXT("grace")), Tag + TEXT(" grace"));
		Check(Actual.Hp == NvnJson::Int(Expected, TEXT("hp")), Tag + TEXT(" hp"));
		Check(Actual.Ac == NvnJson::Int(Expected, TEXT("ac")), Tag + TEXT(" ac"));
		Check(Actual.Bab == NvnJson::Int(Expected, TEXT("bab")), Tag + TEXT(" bab"));
		Check(Actual.Bonus == NvnJson::Int(Expected, TEXT("bonus")), Tag + TEXT(" bonus"));
		Check(Actual.AttackStat == NvnJson::Int(Expected, TEXT("attack_stat")), Tag + TEXT(" attack_stat"));
		Check(Actual.Branch == NvnJson::Int(Expected, TEXT("branch")), Tag + TEXT(" branch"));
		Check(Actual.Crit == NvnJson::Int(Expected, TEXT("crit")), Tag + TEXT(" crit"));
		// 快照里 stats.feats 是专长键字符串，需要先换算成下标再比较。
		TArray<int32> ExpectFeats;
		for (const FString& Key : NvnJson::Strings(Expected, TEXT("feats")))
		{
			ExpectFeats.Add(Rules.RoleOfFeatKey(Key));
		}
		Check(Actual.Feats == ExpectFeats, Tag + TEXT(" feats"));

		const TArray<TSharedPtr<FJsonValue>> Resists = NvnJson::Array(Expected, TEXT("resists"));
		Check(Actual.Resists.Num() == Resists.Num(), Tag + TEXT(" resists 数量"));
		for (const TSharedPtr<FJsonValue>& ResistValue : Resists)
		{
			const TSharedPtr<FJsonObject> ResistObj = ResistValue->AsObject();
			const int32 Kind = Rules.RoleOfDamageKey(NvnJson::Str(ResistObj, TEXT("key")));
			Check(Actual.Resists.FindRef(Kind) == NvnJson::Int(ResistObj, TEXT("value")), Tag + TEXT(" resist ") + NvnJson::Str(ResistObj, TEXT("key")));
		}

		TArray<int32> ExpectActive;
		for (const FString& Key : NvnJson::Strings(Obj, TEXT("active_skills")))
		{
			ExpectActive.Add(Rules.RoleOfSkillKey(Key));
		}
		Check(ActiveSkills(Card) == ExpectActive, Tag + TEXT(" active_skills"));

		for (const TSharedPtr<FJsonValue>& HintValue : NvnJson::Array(Obj, TEXT("hints")))
		{
			const TSharedPtr<FJsonObject> HintObj = HintValue->AsObject();
			const int32 Skill = Rules.RoleOfSkillKey(NvnJson::Str(HintObj, TEXT("key")));
			Check(DescribeSkill(Skill, Card.Level, Actual.ModMain) == NvnJson::Str(HintObj, TEXT("describe")),
				Tag + TEXT(" describe ") + NvnJson::Str(HintObj, TEXT("key")));
		}
	}

	// ---- 数值表 --------------------------------------------------------
	const TSharedPtr<FJsonObject> Tables = Root->GetObjectField(TEXT("tables"));
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Tables, TEXT("modifiers")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Score = NvnJson::Int(Obj, TEXT("score"));
		Check(Modifier(Score) == NvnJson::Int(Obj, TEXT("mod")), FString::Printf(TEXT("调整值 %d"), Score));
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Tables, TEXT("progression")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Role = NvnJson::Int(Obj, TEXT("role"));
		for (const TSharedPtr<FJsonValue>& RowValue : NvnJson::Array(Obj, TEXT("rows")))
		{
			const TSharedPtr<FJsonObject> Row = RowValue->AsObject();
			const int32 Level = NvnJson::Int(Row, TEXT("level"));
			const FString Tag = FString::Printf(TEXT("进度 role=%d level=%d"), Role, Level);
			Check(BabFor(Role, Level) == NvnJson::Int(Row, TEXT("bab")), Tag + TEXT(" bab"));
			const TArray<int32> ExpectSaves = NvnJson::Ints(Row, TEXT("base_saves"));
			for (int32 Kind = 0; Kind < ExpectSaves.Num(); ++Kind)
			{
				Check(BaseSave(Role, Level, Kind) == ExpectSaves[Kind], Tag + FString::Printf(TEXT(" base_save %d"), Kind));
			}
			Check(DirectCount(Role, Level) == NvnJson::Int(Row, TEXT("direct_count")), Tag + TEXT(" direct_count"));
			Check(MissileCount(Level) == NvnJson::Int(Row, TEXT("missiles")), Tag + TEXT(" missiles"));
		}
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Tables, TEXT("save_dc")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const FString SkillKey = NvnJson::Str(Obj, TEXT("key"));
		const int32 Skill = Rules.RoleOfSkillKey(SkillKey);
		if (Rules.FindSkill(Skill) == nullptr)
		{
			// 快照的豁免表导出自 balance.gd 的全量技能，enums.skill_keys 也含旧版技能键，
			// 但这些技能不在现行职业树的 38 项里，界面与规则转写都不涉及，这里跳过并记录。
			if (OutSkipped)
			{
				OutSkipped->Add(SkillKey);
			}
			continue;
		}
		const TArray<TSharedPtr<FJsonValue>> Grid = NvnJson::Array(Obj, TEXT("dc_by_level_and_mod"));
		for (int32 LevelIndex = 0; LevelIndex < Grid.Num(); ++LevelIndex)
		{
			const TArray<TSharedPtr<FJsonValue>> Row = Grid[LevelIndex]->AsArray();
			for (int32 Mod = 0; Mod < Row.Num(); ++Mod)
			{
				const int32 Expect = FMath::RoundToInt(Row[Mod]->AsNumber());
				Check(SaveDc(Skill, LevelIndex + 1, Mod) == Expect,
					FString::Printf(TEXT("豁免难度 %s level=%d mod=%d"), *NvnJson::Str(Obj, TEXT("key")), LevelIndex + 1, Mod));
			}
		}
	}

	// ---- 提示文本 ------------------------------------------------------
	for (const FNvnSkill& Skill : Rules.Skills)
	{
		Check(BuildHint(Skill.Id) == Skill.Hint, FString::Printf(TEXT("技能提示 %s"), *Skill.Key));
	}
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Root, TEXT("hint_samples")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Skill = Rules.RoleOfSkillKey(NvnJson::Str(Obj, TEXT("key")));
		const int32 Level = NvnJson::Int(Obj, TEXT("level"));
		const int32 Mod = NvnJson::Int(Obj, TEXT("mod"));
		const FString Tag = FString::Printf(TEXT("提示样本 %s level=%d mod=%d"), *NvnJson::Str(Obj, TEXT("key")), Level, Mod);
		Check(SkillHint(Skill, Level, Mod) == NvnJson::Str(Obj, TEXT("hint")), Tag + TEXT(" hint"));
		Check(DescribeSkill(Skill, Level, Mod) == NvnJson::Str(Obj, TEXT("describe")), Tag + TEXT(" describe"));
	}

	// ---- 伤害与豁免的界面相关部分 --------------------------------------
	const TSharedPtr<FJsonObject> Damage = Root->GetObjectField(TEXT("damage"));
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Damage, TEXT("intervals")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Low = NvnJson::Int(Obj, TEXT("low"));
		Check(CritInterval(Low) == NvnJson::Str(Obj, TEXT("text")), FString::Printf(TEXT("重击区间 %d"), Low));
	}
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Damage, TEXT("thresholds")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const bool bTwoHanded = NvnJson::Bool(Obj, TEXT("two_handed"));
		const bool bImproved = NvnJson::Bool(Obj, TEXT("improved"));
		Check(CritThreshold(bTwoHanded, bImproved) == NvnJson::Int(Obj, TEXT("threshold")),
			FString::Printf(TEXT("重击阈值 two=%d improved=%d"), bTwoHanded ? 1 : 0, bImproved ? 1 : 0));
	}
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Damage, TEXT("crits")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Roll = NvnJson::Int(Obj, TEXT("roll"));
		const bool bHit = NvnJson::Bool(Obj, TEXT("hit"));
		const int32 Minimum = NvnJson::Int(Obj, TEXT("minimum"));
		const bool bCrit = bHit && Roll >= Minimum && Roll <= 20;
		Check(bCrit == NvnJson::Bool(Obj, TEXT("crit")), FString::Printf(TEXT("重击判定 roll=%d hit=%d min=%d"), Roll, bHit ? 1 : 0, Minimum));
	}
	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Damage, TEXT("saves")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const int32 Die = NvnJson::Int(Obj, TEXT("die"));
		const int32 Bonus = NvnJson::Int(Obj, TEXT("bonus"));
		const int32 Dc = NvnJson::Int(Obj, TEXT("dc"));
		Check(Succeeds(Die, Bonus, Dc) == NvnJson::Bool(Obj, TEXT("success")),
			FString::Printf(TEXT("豁免判定 die=%d bonus=%d dc=%d"), Die, Bonus, Dc));
	}

	// ---- 阵容校验 ------------------------------------------------------
	const TSharedPtr<FJsonObject> Validation = Root->GetObjectField(TEXT("validation"));
	auto Mutate = [this](TArray<TArray<FNvnCard>>& Teams, const FString& Name) -> bool
	{
		if (Name == TEXT("team_size_mismatch"))
		{
			Teams[1].Pop();
			return true;
		}
		if (Name == TEXT("team_empty"))
		{
			Teams[0].Reset();
			return true;
		}
		FNvnCard& Card = Teams[0][0];
		if (Name == TEXT("score_total_off")) { Card.Scores[0] += 1; return true; }
		if (Name == TEXT("score_below_min")) { Card.Scores[0] = 7; Card.Scores[1] += 1; return true; }
		if (Name == TEXT("score_above_max")) { Card.Scores[0] = 19; Card.Scores[1] -= 1; return true; }
		if (Name == TEXT("feats_short")) { Card.Feats = { ImprovedFeat, ToughFeat }; return true; }
		if (Name == TEXT("feats_duplicate")) { Card.Feats = { ImprovedFeat, ImprovedFeat, MobileFeat }; return true; }
		if (Name == TEXT("feats_out_of_range")) { Card.Feats = { ImprovedFeat, ToughFeat, 8 }; return true; }
		if (Name == TEXT("branch_not_in_role")) { Card.Branch = Rules.RoleOfBranchKey(TEXT("SHADOW")); return true; }
		if (Name == TEXT("skills_not_branch_set"))
		{
			Card.Skills = { Rules.RoleOfSkillKey(TEXT("WIND")), Rules.RoleOfSkillKey(TEXT("POWER_HIT")),
				Rules.RoleOfSkillKey(TEXT("CLEAVE")), Rules.RoleOfSkillKey(TEXT("MUTAGEN")) };
			return true;
		}
		if (Name == TEXT("book_col_out_of_range")) { Card.Book = { 0, 1, 2, 4 }; return true; }
		if (Name == TEXT("book_short")) { Card.Book = { 0, 1, 2 }; return true; }
		if (Name == TEXT("level_out_of_range")) { Card.Level = 7; return true; }
		if (Name == TEXT("race_out_of_range")) { Card.Race = 4; return true; }
		if (Name == TEXT("agent_out_of_range")) { Card.Agent = 3; return true; }
		if (Name == TEXT("face_out_of_range")) { Card.Face = 99; return true; }
		if (Name == TEXT("gear_slot_unknown")) { Card.Equipment.Add(TEXT("cloak"), TEXT("x")); return true; }
		return false;
	};

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Validation, TEXT("teams")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const FString Name = NvnJson::Str(Obj, TEXT("name"));
		const bool bExpect = NvnJson::Bool(Obj, TEXT("expect"));

		TArray<TArray<FNvnCard>> Teams;
		bool bBuilt = false;
		if (Name.StartsWith(TEXT("defaults_")))
		{
			const FString Tail = Name.Mid(9);
			const int32 Split = Tail.Find(TEXT("v"));
			if (Split > 0)
			{
				Teams = Defaults(FCString::Atoi(*Tail.Left(Split)));
				bBuilt = true;
			}
		}
		if (!bBuilt)
		{
			Teams = Defaults(3);
			bBuilt = Mutate(Teams, Name);
		}
		Check(bBuilt, FString::Printf(TEXT("未知阵容校验用例 %s"), *Name));
		if (bBuilt)
		{
			Check(ValidTeams(Teams) == bExpect, FString::Printf(TEXT("阵容校验 %s"), *Name));
		}
	}

	for (const TSharedPtr<FJsonValue>& Value : NvnJson::Array(Validation, TEXT("legal_build")))
	{
		const TSharedPtr<FJsonObject> Obj = Value->AsObject();
		const FString Name = NvnJson::Str(Obj, TEXT("name"));
		const int32 Role = NvnJson::Int(Obj, TEXT("role"));
		const bool bExpect = NvnJson::Bool(Obj, TEXT("expect"));

		FNvnCard Card = CareerMember(0);
		if (Name.StartsWith(TEXT("default_")))
		{
			if (const FNvnCareer* Career = Rules.FindCareerByRole(Role))
			{
				Card = CareerMember(Career->Group * 4);
			}
		}
		else if (Name == TEXT("mutant_switch"))
		{
			Card.Branch = MutantBranch;
			if (const FNvnBranch* Branch = Rules.FindBranch(MutantBranch))
			{
				Card.Skills = Branch->Skills;
			}
		}
		Check(LegalBuild(Card, Role) == bExpect, FString::Printf(TEXT("构筑合法性 %s"), *Name));
	}

	return OutFailures.Num() == 0;
}
