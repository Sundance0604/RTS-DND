#pragma once

#include "CoreMinimal.h"
#include "NvnDraftTypes.h"

/** 一组装备选项（体型 × 握持方式）。 */
struct FNvnGearEntry
{
	FString Body;
	FString Grip;
	int32 CareerGroup = 0;
	TArray<FString> Slots;
	TMap<FString, TArray<TPair<FString, FString>>> Options;
	TMap<FString, FString> Defaults;
};

/** 界面侧的模拟数据：文案、配色、素材路径与装备目录。 */
struct FNvnMockData
{
	FString AssetRoot;
	TMap<FString, FString> Assets;
	TMap<FString, FString> UiText;
	TMap<FString, FLinearColor> Palette;
	TArray<FNvnGearEntry> Gear;
	TMap<FString, FString> GearCategories;
	TMap<int32, FString> GripByGroup;
	float YawDefault = 3.54f;
	FVector2D PreviewOrigin = FVector2D(563.0, 0.0);
	FVector2D PreviewSize = FVector2D(464.0, 732.0);

	bool Load(const FString& Path, FString& OutError);

	FString Text(const FString& Key) const;
	FLinearColor Color(const FString& Name) const;
	FString AssetPath(const FString& Id) const;

};

/** 读取 nvn_mock.json 的装备目录，作为 INvnGearCatalog 的原型实现。 */
class FNvnMockGearCatalog : public INvnGearCatalog
{
public:
	explicit FNvnMockGearCatalog(const FNvnMockData& InMock) : Mock(InMock) {}

	virtual bool OptionsFor(const FString& Body, const FString& Grip, const FString& Slot, TArray<TPair<FString, FString>>& OutOptions) const override;
	virtual FString DefaultFor(const FString& Body, const FString& Grip, const FString& Slot) const override;
	virtual TArray<FString> SlotsFor(const FString& Body, const FString& Grip) const override;

private:
	const FNvnGearEntry* Find(const FString& Body, const FString& Grip) const;

	const FNvnMockData& Mock;
};
