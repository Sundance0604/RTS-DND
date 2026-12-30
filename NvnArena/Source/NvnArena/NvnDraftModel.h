#pragma once

#include "CoreMinimal.h"
#include "NvnDraftTypes.h"

class FNvnSnapshotRules;
struct FNvnMockData;
class INvnDraftStore;
class INvnGearCatalog;

/**
 * 配队页的状态与动作。
 *
 * 动作字符串与 Godot draft.gd 的 choose() 一一对应，只保留现行职业树相关动作：
 * side / member / count / face / look / gear / page / close / equip / race / prey /
 * agent / branch / feat / learn / book / prepare / slot / level / minus / plus /
 * mirror / reset / load / save / play。
 * 旧版的 mode / old / skill 动作已按迁移要求排除。
 */
class FNvnDraftModel
{
public:
	FNvnDraftModel(const FNvnSnapshotRules& InRules, const FNvnMockData& InMock, INvnDraftStore& InStore, const INvnGearCatalog& InGear);

	/** 回到 3v3 默认阵容。 */
	void Reset();

	void Choose(const FString& Action);

	const FNvnCard& Card() const;
	FNvnCard& Card();

	int32 Spare(const FNvnCard& InCard) const;
	int32 Spare() const;

	int32 CareerGroup() const;
	FString Body() const;
	FString Grip() const;

	TArray<FString> GearSlots() const;
	bool GearOptions(const FString& SlotName, TArray<TPair<FString, FString>>& OutRows) const;
	FString Equipped(const FString& SlotName) const;
	FString GearLabel(const FString& SlotName) const;

	TArray<TArray<FNvnCard>> Teams;
	int32 Side = 0;
	int32 MemberIndex = 0;
	int32 Slot = 0;
	FString Choosing;
	int32 Page = 0;
	float Yaw = 3.54f;
	FVector2D Pointer = FVector2D(-1.0, -1.0);
	FString Tip;
	FString Notice;
	bool bTurning = false;
	bool bEntered = false;

	const FNvnSnapshotRules& Rules;
	const FNvnMockData& Mock;
	INvnDraftStore& Store;
	const INvnGearCatalog& Gear;

private:
	/** 镜像 draft.gd update_model()：丢弃不适配当前体型的装备。 */
	void RefreshGear();
};
