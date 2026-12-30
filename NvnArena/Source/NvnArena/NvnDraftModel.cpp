#include "NvnDraftModel.h"

#include "NvnDraftData.h"
#include "NvnDraftMock.h"

FNvnDraftModel::FNvnDraftModel(const FNvnSnapshotRules& InRules, const FNvnMockData& InMock, INvnDraftStore& InStore, const INvnGearCatalog& InGear)
	: Rules(InRules)
	, Mock(InMock)
	, Store(InStore)
	, Gear(InGear)
{
	Reset();
}

void FNvnDraftModel::Reset()
{
	Teams = Rules.Defaults(3);
	Side = 0;
	MemberIndex = 0;
	Slot = 0;
	Choosing.Empty();
	Page = 0;
	Yaw = Mock.YawDefault;
	Pointer = FVector2D(-1.0, -1.0);
	Tip.Empty();
	Notice.Empty();
	bTurning = false;
	bEntered = false;
}

const FNvnCard& FNvnDraftModel::Card() const
{
	static FNvnCard Fallback;
	const TArray<FNvnCard>& Team = Teams[Side];
	if (!Team.IsValidIndex(MemberIndex))
	{
		return Fallback;
	}
	return Team[MemberIndex];
}

FNvnCard& FNvnDraftModel::Card()
{
	static FNvnCard Fallback;
	TArray<FNvnCard>& Team = Teams[Side];
	if (!Team.IsValidIndex(MemberIndex))
	{
		return Fallback;
	}
	return Team[MemberIndex];
}

int32 FNvnDraftModel::Spare(const FNvnCard& InCard) const
{
	return Rules.Spare(InCard);
}

int32 FNvnDraftModel::Spare() const
{
	return Rules.Spare(Card());
}

int32 FNvnDraftModel::CareerGroup() const
{
	return FMath::Clamp(Card().Face / 4, 0, 3);
}

FString FNvnDraftModel::Body() const
{
	const FNvnRulesData& Data = Rules.Data();
	const int32 Face = Card().Face;
	if (Data.Characters.IsValidIndex(Face))
	{
		return Data.Characters[Face].bMale ? TEXT("M") : TEXT("F");
	}
	return TEXT("F");
}

FString FNvnDraftModel::Grip() const
{
	if (const FString* Found = Mock.GripByGroup.Find(CareerGroup()))
	{
		return *Found;
	}
	return TEXT("HEAVY");
}

TArray<FString> FNvnDraftModel::GearSlots() const
{
	return Gear.SlotsFor(Body(), Grip());
}

bool FNvnDraftModel::GearOptions(const FString& SlotName, TArray<TPair<FString, FString>>& OutRows) const
{
	return Gear.OptionsFor(Body(), Grip(), SlotName, OutRows);
}

FString FNvnDraftModel::Equipped(const FString& SlotName) const
{
	if (const FString* Found = Card().Equipment.Find(SlotName))
	{
		return *Found;
	}
	return Gear.DefaultFor(Body(), Grip(), SlotName);
}

FString FNvnDraftModel::GearLabel(const FString& SlotName) const
{
	TArray<TPair<FString, FString>> Rows;
	if (!GearOptions(SlotName, Rows))
	{
		return FString();
	}
	const FString Current = Equipped(SlotName);
	for (const TPair<FString, FString>& Row : Rows)
	{
		if (Row.Key == Current)
		{
			return Row.Value;
		}
	}
	return Rows.Num() > 0 ? Rows[0].Value : FString();
}

void FNvnDraftModel::RefreshGear()
{
	FNvnCard& Current = Card();
	if (Current.Equipment.Num() == 0)
	{
		return;
	}
	const TArray<FString> Slots = GearSlots();
	TArray<FString> Stale;
	for (const TPair<FString, FString>& Pair : Current.Equipment)
	{
		bool bValid = false;
		if (Slots.Contains(Pair.Key))
		{
			TArray<TPair<FString, FString>> Rows;
			if (GearOptions(Pair.Key, Rows))
			{
				for (const TPair<FString, FString>& Row : Rows)
				{
					if (Row.Key == Pair.Value)
					{
						bValid = true;
						break;
					}
				}
			}
		}
		if (!bValid)
		{
			Stale.Add(Pair.Key);
		}
	}
	if (Stale.Num() > 0)
	{
		for (const FString& Key : Stale)
		{
			Current.Equipment.Remove(Key);
		}
		Notice = Mock.Text(TEXT("notice_gear_reset"));
	}
}

void FNvnDraftModel::Choose(const FString& Action)
{
	TArray<FString> Args;
	Action.ParseIntoArray(Args, TEXT(":"), false);
	if (Args.Num() == 0)
	{
		return;
	}

	const FNvnRulesData& Data = Rules.Data();
	const FString Kind = Args[0];
	const int32 Value = Args.Num() > 1 ? FCString::Atoi(*Args[1]) : 0;
	const int32 Value2 = Args.Num() > 2 ? FCString::Atoi(*Args[2]) : 0;

	Notice.Empty();

	if (Kind == TEXT("side"))
	{
		Side = FMath::Clamp(Value, 0, 1);
		Slot = 0;
	}
	else if (Kind == TEXT("member"))
	{
		if (Value < 0 || Value >= Teams[Side].Num())
		{
			return;
		}
		MemberIndex = Value;
		Slot = 0;
	}
	else if (Kind == TEXT("count"))
	{
		const int32 N = FMath::Clamp(Teams[0].Num() + Value, 1, Data.MaxN);
		for (int32 TeamIndex = 0; TeamIndex < 2; ++TeamIndex)
		{
			while (Teams[TeamIndex].Num() > N)
			{
				Teams[TeamIndex].Pop();
			}
			while (Teams[TeamIndex].Num() < N)
			{
				const int32 Face = ((N - 1) % 4) * 4 + TeamIndex;
				Teams[TeamIndex].Add(Rules.CareerMember(Face));
			}
		}
		MemberIndex = FMath::Min(MemberIndex, N - 1);
		Slot = 0;
	}
	else if (Kind == TEXT("face") || Kind == TEXT("look"))
	{
		if (!Data.Characters.IsValidIndex(Value) || !Data.Characters.IsValidIndex(Card().Face))
		{
			return;
		}
		const int32 CurrentRole = Data.Characters[Card().Face].Career;
		const int32 TargetRole = Data.Characters[Value].Career;
		if (Kind == TEXT("face") && CurrentRole == TargetRole)
		{
			return;
		}
		if (CurrentRole != TargetRole)
		{
			FNvnCard Next = Rules.CareerMember(Value);
			Next.Level = Card().Level;
			Teams[Side][MemberIndex] = Next;
			Slot = 0;
		}
		else
		{
			Card().Face = Value;
		}
	}
	else if (Kind == TEXT("gear"))
	{
		Choosing = Args.Num() > 1 ? Args[1] : FString();
		Page = 0;
		TArray<TPair<FString, FString>> Rows;
		if (GearOptions(Choosing, Rows))
		{
			const FString Current = Equipped(Choosing);
			for (int32 i = 0; i < Rows.Num(); ++i)
			{
				if (Rows[i].Key == Current)
				{
					Page = i / 12;
					break;
				}
			}
		}
	}
	else if (Kind == TEXT("page"))
	{
		Page = FMath::Max(0, Page + Value);
	}
	else if (Kind == TEXT("close"))
	{
		Choosing.Empty();
	}
	else if (Kind == TEXT("equip"))
	{
		TArray<TPair<FString, FString>> Rows;
		if (!Choosing.IsEmpty() && GearOptions(Choosing, Rows) && Rows.IsValidIndex(Value))
		{
			Card().Equipment.Add(Choosing, Rows[Value].Key);
		}
		Choosing.Empty();
	}
	else if (Kind == TEXT("race"))
	{
		Card().Race = (Card().Race + 1) % Data.Races.Num();
	}
	else if (Kind == TEXT("prey"))
	{
		Card().Prey = (Card().Prey + 1) % Data.Races.Num();
	}
	else if (Kind == TEXT("agent"))
	{
		Card().Agent = (Card().Agent + 1) % 3;
	}
	else if (Kind == TEXT("branch"))
	{
		const FNvnCareer* Career = Data.FindCareerByRole(Rules.RoleOf(Card()));
		const FNvnBranch* Branch = nullptr;
		if (Career)
		{
			for (const FNvnBranch& Candidate : Career->Branches)
			{
				if (Candidate.Id == Value)
				{
					Branch = &Candidate;
					break;
				}
			}
		}
		if (!Branch)
		{
			return;
		}
		Card().Branch = Value;
		Card().Skills = Branch->Skills;
	}
	else if (Kind == TEXT("feat"))
	{
		Choosing = TEXT("feat");
		Slot = Value;
	}
	else if (Kind == TEXT("learn"))
	{
		FNvnCard& Current = Card();
		const int32 Previous = Current.Feats.IndexOfByKey(Value);
		if (Previous >= 0 && Current.Feats.IsValidIndex(Slot))
		{
			Current.Feats[Previous] = Current.Feats[Slot];
		}
		if (Current.Feats.IsValidIndex(Slot))
		{
			Current.Feats[Slot] = Value;
		}
		Choosing.Empty();
	}
	else if (Kind == TEXT("book"))
	{
		Choosing = TEXT("book");
	}
	else if (Kind == TEXT("prepare"))
	{
		if (Card().Book.IsValidIndex(Value))
		{
			Card().Book[Value] = Value2;
		}
	}
	else if (Kind == TEXT("slot"))
	{
		if (Value >= 0 && Value < Card().Skills.Num())
		{
			Slot = Value;
		}
	}
	else if (Kind == TEXT("level"))
	{
		Card().Level = FMath::Clamp(Card().Level + Value, 1, 6);
		Slot = 0;
	}
	else if (Kind == TEXT("minus"))
	{
		if (Card().Scores.IsValidIndex(Value) && Card().Scores[Value] > Data.MinScore)
		{
			Card().Scores[Value] -= 1;
		}
	}
	else if (Kind == TEXT("plus"))
	{
		if (!Card().Scores.IsValidIndex(Value))
		{
			return;
		}
		if (Spare() <= 0)
		{
			Notice = Mock.Text(TEXT("notice_no_points"));
		}
		else if (Card().Scores[Value] < Data.MaxScore)
		{
			Card().Scores[Value] += 1;
		}
	}
	else if (Kind == TEXT("mirror"))
	{
		Teams[1] = Teams[0];
		Notice = Mock.Text(TEXT("notice_mirrored"));
	}
	else if (Kind == TEXT("reset"))
	{
		Teams[Side][MemberIndex] = Rules.CareerMember(Card().Face);
		Slot = 0;
	}
	else if (Kind == TEXT("load"))
	{
		TArray<TArray<FNvnCard>> Loaded;
		if (!Store.Load(Loaded) || Loaded.Num() != 2 || Loaded[0].Num() == 0 || Loaded[0].Num() != Loaded[1].Num())
		{
			Loaded = Rules.Defaults(3);
		}
		Teams = Loaded;
		MemberIndex = 0;
		Slot = 0;
		Notice = Mock.Text(TEXT("notice_loaded"));
	}
	else if (Kind == TEXT("save") || Kind == TEXT("play"))
	{
		if (!Rules.ValidTeams(Teams))
		{
			bool bFound = false;
			for (int32 TeamIndex = 0; TeamIndex < 2 && !bFound; ++TeamIndex)
			{
				for (int32 i = 0; i < Teams[TeamIndex].Num() && !bFound; ++i)
				{
					if (Spare(Teams[TeamIndex][i]) > 0)
					{
						Side = TeamIndex;
						MemberIndex = i;
						Slot = 0;
						bFound = true;
					}
				}
			}
			Notice = bFound ? Mock.Text(TEXT("notice_unspent")) : Mock.Text(TEXT("notice_invalid"));
		}
		else if (!Store.Save(Teams))
		{
			Notice = Mock.Text(TEXT("notice_save_failed"));
		}
		else if (Kind == TEXT("play"))
		{
			bEntered = true;
		}
		else
		{
			Notice = Mock.Text(TEXT("notice_saved"));
		}
	}

	RefreshGear();
}
