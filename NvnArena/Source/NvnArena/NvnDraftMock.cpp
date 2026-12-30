#include "NvnDraftMock.h"

#include "Dom/JsonObject.h"
#include "Dom/JsonValue.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"

namespace NvnMockJson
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

	static FString Str(const TSharedPtr<FJsonObject>& Obj, const FString& Field)
	{
		FString Text;
		return (Obj.IsValid() && Obj->TryGetStringField(Field, Text)) ? Text : FString();
	}

	static int32 Int(const TSharedPtr<FJsonObject>& Obj, const FString& Field, int32 Default = 0)
	{
		double Number = 0.0;
		return (Obj.IsValid() && Obj->TryGetNumberField(Field, Number)) ? FMath::RoundToInt(Number) : Default;
	}

	static double Num(const TSharedPtr<FJsonObject>& Obj, const FString& Field, double Default = 0.0)
	{
		double Number = 0.0;
		return (Obj.IsValid() && Obj->TryGetNumberField(Field, Number)) ? Number : Default;
	}

	/** 解析 Godot 的 Color("rrggbb") / Color("rrggbbaa") 十六进制串。 */
	static FLinearColor Hex(const FString& In)
	{
		FString Value = In;
		Value.RemoveFromStart(TEXT("#"));
		if (Value.Len() != 6 && Value.Len() != 8)
		{
			return FLinearColor::White;
		}
		const uint32 R = static_cast<uint32>(FCString::Strtoi(*Value.Mid(0, 2), nullptr, 16));
		const uint32 G = static_cast<uint32>(FCString::Strtoi(*Value.Mid(2, 2), nullptr, 16));
		const uint32 B = static_cast<uint32>(FCString::Strtoi(*Value.Mid(4, 2), nullptr, 16));
		const uint32 A = (Value.Len() == 8) ? static_cast<uint32>(FCString::Strtoi(*Value.Mid(6, 2), nullptr, 16)) : 255u;
		return FLinearColor(FColor(static_cast<uint8>(R), static_cast<uint8>(G), static_cast<uint8>(B), static_cast<uint8>(A)));
	}
}

bool FNvnMockData::Load(const FString& Path, FString& OutError)
{

	FString Text;
	if (!FFileHelper::LoadFileToString(Text, *Path))
	{
		OutError = FString::Printf(TEXT("无法读取模拟数据：%s"), *Path);
		return false;
	}

	TSharedPtr<FJsonObject> Root;
	TSharedRef<TJsonReader<>> Reader = TJsonReaderFactory<>::Create(Text);
	if (!FJsonSerializer::Deserialize(Reader, Root) || !Root.IsValid())
	{
		OutError = TEXT("模拟数据不是合法 JSON");
		return false;
	}

	if (const TSharedPtr<FJsonObject> Layout = Root->GetObjectField(TEXT("layout")))
	{
		YawDefault = static_cast<float>(NvnMockJson::Num(Layout, TEXT("yaw_default"), 3.54));
		const TArray<TSharedPtr<FJsonValue>> Rect = NvnMockJson::Array(Layout, TEXT("preview_rect"));
		if (Rect.Num() == 4)
		{
			PreviewOrigin = FVector2D(Rect[0]->AsNumber(), Rect[1]->AsNumber());
			PreviewSize = FVector2D(Rect[2]->AsNumber(), Rect[3]->AsNumber());
		}
	}

	if (const TSharedPtr<FJsonObject> PaletteObj = Root->GetObjectField(TEXT("palette")))
	{
		for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : PaletteObj->Values)
		{
			Palette.Add(Pair.Key, NvnMockJson::Hex(Pair.Value->AsString()));
		}
	}

	if (const TSharedPtr<FJsonObject> TextObj = Root->GetObjectField(TEXT("ui_text")))
	{
		for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : TextObj->Values)
		{
			if (const TSharedPtr<FJsonObject> Entry = Pair.Value->AsObject())
			{
				UiText.Add(Pair.Key, NvnMockJson::Str(Entry, TEXT("text")));
			}
		}
	}

	if (const TSharedPtr<FJsonObject> AssetsObj = Root->GetObjectField(TEXT("assets")))
	{
		AssetRoot = FPaths::ConvertRelativePathToFull(FPaths::GetPath(Path) / NvnMockJson::Str(AssetsObj, TEXT("root")));
		if (const TSharedPtr<FJsonObject> Items = AssetsObj->GetObjectField(TEXT("items")))
		{
			for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Items->Values)
			{
				Assets.Add(Pair.Key, Pair.Value->AsString());
			}
		}
	}

	if (const TSharedPtr<FJsonObject> GearObj = Root->GetObjectField(TEXT("gear")))
	{
		if (const TSharedPtr<FJsonObject> Categories = GearObj->GetObjectField(TEXT("categories")))
		{
			for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Categories->Values)
			{
				GearCategories.Add(Pair.Key, Pair.Value->AsString());
			}
		}
		if (const TSharedPtr<FJsonObject> Grips = GearObj->GetObjectField(TEXT("grip_by_career_group")))
		{
			for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Grips->Values)
			{
				GripByGroup.Add(FCString::Atoi(*Pair.Key), Pair.Value->AsString());
			}
		}
		for (const TSharedPtr<FJsonValue>& Value : NvnMockJson::Array(GearObj, TEXT("catalog")))
		{
			const TSharedPtr<FJsonObject> Obj = Value->AsObject();
			FNvnGearEntry Entry;
			Entry.Body = NvnMockJson::Str(Obj, TEXT("body"));
			Entry.Grip = NvnMockJson::Str(Obj, TEXT("grip"));
			Entry.CareerGroup = NvnMockJson::Int(Obj, TEXT("career_group"));
			for (const TSharedPtr<FJsonValue>& SlotValue : NvnMockJson::Array(Obj, TEXT("slots")))
			{
				Entry.Slots.Add(SlotValue->AsString());
			}
			if (const TSharedPtr<FJsonObject> Options = Obj->GetObjectField(TEXT("options")))
			{
				for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Options->Values)
				{
					TArray<TPair<FString, FString>> Rows;
					for (const TSharedPtr<FJsonValue>& RowValue : Pair.Value->AsArray())
					{
						const TArray<TSharedPtr<FJsonValue>> Row = RowValue->AsArray();
						if (Row.Num() >= 2)
						{
							Rows.Add(TPair<FString, FString>(Row[0]->AsString(), Row[1]->AsString()));
						}
					}
					Entry.Options.Add(Pair.Key, Rows);
				}
			}
			if (const TSharedPtr<FJsonObject> Defaults = Obj->GetObjectField(TEXT("defaults")))
			{
				for (const TPair<FString, TSharedPtr<FJsonValue>>& Pair : Defaults->Values)
				{
					Entry.Defaults.Add(Pair.Key, Pair.Value->AsString());
				}
			}
			Gear.Add(Entry);
		}
	}

	if (UiText.Num() == 0 || Palette.Num() == 0 || Gear.Num() == 0)
	{
		OutError = FString::Printf(TEXT("模拟数据不完整：文案 %d，配色 %d，装备目录 %d"), UiText.Num(), Palette.Num(), Gear.Num());
		return false;
	}
	return true;
}

FString FNvnMockData::Text(const FString& Key) const
{
	if (const FString* Found = UiText.Find(Key))
	{
		return *Found;
	}
	return Key;
}

FLinearColor FNvnMockData::Color(const FString& Name) const
{
	if (const FLinearColor* Found = Palette.Find(Name))
	{
		return *Found;
	}
	return FLinearColor::White;
}

FString FNvnMockData::AssetPath(const FString& Id) const
{
	if (const FString* Relative = Assets.Find(Id))
	{
		return FPaths::ConvertRelativePathToFull(AssetRoot / *Relative);
	}
	return FString();
}

const FNvnGearEntry* FNvnMockGearCatalog::Find(const FString& Body, const FString& Grip) const
{
	for (const FNvnGearEntry& Entry : Mock.Gear)
	{
		if (Entry.Body == Body && Entry.Grip == Grip)
		{
			return &Entry;
		}
	}
	return nullptr;
}

bool FNvnMockGearCatalog::OptionsFor(const FString& Body, const FString& Grip, const FString& Slot, TArray<TPair<FString, FString>>& OutOptions) const
{
	const FNvnGearEntry* Entry = Find(Body, Grip);
	if (!Entry)
	{
		return false;
	}
	if (const TArray<TPair<FString, FString>>* Rows = Entry->Options.Find(Slot))
	{
		OutOptions = *Rows;
		return true;
	}
	return false;
}

FString FNvnMockGearCatalog::DefaultFor(const FString& Body, const FString& Grip, const FString& Slot) const
{
	const FNvnGearEntry* Entry = Find(Body, Grip);
	if (!Entry)
	{
		return FString();
	}
	if (const FString* Found = Entry->Defaults.Find(Slot))
	{
		return *Found;
	}
	return FString();
}

TArray<FString> FNvnMockGearCatalog::SlotsFor(const FString& Body, const FString& Grip) const
{
	const FNvnGearEntry* Entry = Find(Body, Grip);
	return Entry ? Entry->Slots : TArray<FString>();
}
