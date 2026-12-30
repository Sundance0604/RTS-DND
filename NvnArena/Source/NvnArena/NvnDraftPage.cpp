#include "NvnDraftPage.h"

#include "Brushes/SlateColorBrush.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Engine/Texture2D.h"
#include "Fonts/CompositeFont.h"
#include "Fonts/FontMeasure.h"
#include "Fonts/SlateFontInfo.h"
#include "Framework/Application/SlateApplication.h"
#include "ImageUtils.h"
#include "Input/Events.h"
#include "InputCoreTypes.h"
#include "Misc/Paths.h"
#include "Rendering/DrawElements.h"
#include "Rendering/SlateLayoutTransform.h"
#include "Styling/SlateBrush.h"

#include "NvnDraftData.h"
#include "NvnDraftMock.h"
#include "NvnDraftModel.h"

namespace NvnUi
{
	static const float CanvasW = 1440.0f;
	static const float CanvasH = 810.0f;

	static FBox2D Rect(float X, float Y, float W, float H)
	{
		return FBox2D(FVector2D(X, Y), FVector2D(X + W, Y + H));
	}

	static FBox2D Grow(const FBox2D& R, float Amount)
	{
		return FBox2D(R.Min - FVector2D(Amount, Amount), R.Max + FVector2D(Amount, Amount));
	}

	/** 与 Godot Rect2.has_point 一致：左闭右开。 */
	static bool Has(const FBox2D& R, const FVector2D& P)
	{
		return P.X >= R.Min.X && P.Y >= R.Min.Y && P.X < R.Max.X && P.Y < R.Max.Y;
	}

	static FLinearColor Hex(const TCHAR* Value)
	{
		FString Text(Value);
		Text.RemoveFromStart(TEXT("#"));
		if (Text.Len() != 6 && Text.Len() != 8)
		{
			return FLinearColor::White;
		}
		const uint32 R = static_cast<uint32>(FCString::Strtoi(*Text.Mid(0, 2), nullptr, 16));
		const uint32 G = static_cast<uint32>(FCString::Strtoi(*Text.Mid(2, 2), nullptr, 16));
		const uint32 B = static_cast<uint32>(FCString::Strtoi(*Text.Mid(4, 2), nullptr, 16));
		const uint32 A = (Text.Len() == 8) ? static_cast<uint32>(FCString::Strtoi(*Text.Mid(6, 2), nullptr, 16)) : 255u;
		return FLinearColor(FColor(static_cast<uint8>(R), static_cast<uint8>(G), static_cast<uint8>(B), static_cast<uint8>(A)));
	}

	/**
	 * 把模板里的 %d / %s / %+d 依次替换成给定参数。
	 * 用它代替非字面量格式串，文案仍然只来自 nvn_mock.json。
	 */
	static FString Format(const FString& Template, const TArray<FString>& Args)
	{
		FString Result;
		int32 ArgIndex = 0;
		for (int32 i = 0; i < Template.Len(); ++i)
		{
			if (Template[i] == TEXT('%') && ArgIndex < Args.Num())
			{
				if (i + 1 < Template.Len() && (Template[i + 1] == TEXT('d') || Template[i + 1] == TEXT('s')))
				{
					Result += Args[ArgIndex++];
					++i;
					continue;
				}
				if (i + 2 < Template.Len() && Template[i + 1] == TEXT('+') && Template[i + 2] == TEXT('d'))
				{
					Result += Args[ArgIndex++];
					i += 2;
					continue;
				}
			}
			Result.AppendChar(Template[i]);
		}
		return Result;
	}

	static FString Signed(int32 Value)
	{
		return FString::Printf(TEXT("%+d"), Value);
	}

	static FString ClassIcon(int32 Group)
	{
		static const TCHAR* Icons[4] = {
			TEXT("cache:class_fighter"),
			TEXT("cache:class_wizard"),
			TEXT("cache:class_ranger"),
			TEXT("cache:class_paladin"),
		};
		return (Group >= 0 && Group < 4) ? FString(Icons[Group]) : FString();
	}
}

void SNvnDraftPage::Construct(const FArguments& InArgs)
{
	Rules = InArgs._Rules;
	Mock = InArgs._Mock;
	Model = InArgs._Model;
	Gear = InArgs._Gear;
	Preview = InArgs._Preview;

	if (!InArgs._InitError.IsEmpty())
	{
		ErrorText = InArgs._InitError;
		return;
	}

	if (!Rules || !Mock || !Model || !Gear || !Preview)
	{
		ErrorText = TEXT("配队页缺少数据源。");
		return;
	}

	const FString FontPath = FPaths::EngineContentDir() / TEXT("Slate/Fonts/DroidSansFallback.ttf");
	if (!FPaths::FileExists(FontPath))
	{
		ErrorText = FString::Printf(TEXT("找不到界面字体：%s"), *FontPath);
		return;
	}
	Font = MakeShared<FCompositeFont>(FName(TEXT("NvnDraft")), FontPath, EFontHinting::Default, EFontLoadingPolicy::LazyLoad);

	if (!FSlateApplication::IsInitialized())
	{
		ErrorText = TEXT("Slate 应用未初始化。");
		return;
	}
	Measure = FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
}

SNvnDraftPage::~SNvnDraftPage()
{
	// 进程退出时 UObject 数组与 Slate 渲染器可能已被销毁，此时再调用 RemoveFromRoot()
	// 会触发 FUObjectArray::IndexToObject 的断言；进程即将结束，也不存在泄漏问题。
	if (!IsEngineExitRequested() && !GIsCriticalError)
	{
		for (UTexture2D* Texture : RootedTextures)
		{
			if (IsValid(Texture) && Texture->IsRooted())
			{
				Texture->RemoveFromRoot();
			}
		}
		Font.Reset();
		Measure.Reset();
	}
	RootedTextures.Empty();
	TextureCache.Empty();
	BrushCache.Empty();
}

FVector2D SNvnDraftPage::ComputeDesiredSize(float LayoutScaleMultiplier) const
{
	return FVector2D(NvnUi::CanvasW, NvnUi::CanvasH);
}

bool SNvnDraftPage::FindButton(const FString& Id, FBox2D& OutBox) const
{
	if (const FBox2D* Found = Hit.Find(Id))
	{
		OutBox = *Found;
		return true;
	}
	return false;
}

FLinearColor SNvnDraftPage::Hex(const TCHAR* Value) const
{
	return NvnUi::Hex(Value);
}

FVector2D SNvnDraftPage::ToDesign(const FGeometry& MyGeometry, const FVector2D& Screen) const
{
	const FVector2D Local = MyGeometry.AbsoluteToLocal(Screen);
	const FVector2D Size = MyGeometry.GetLocalSize();
	const float Scale = FMath::Max(0.05f, static_cast<float>(FMath::Min(Size.X / NvnUi::CanvasW, Size.Y / NvnUi::CanvasH)));
	const FVector2D Origin((Size.X - NvnUi::CanvasW * Scale) * 0.5, (Size.Y - NvnUi::CanvasH * Scale) * 0.5);
	return (Local - Origin) / Scale;
}

bool SNvnDraftPage::Hot(const FBox2D& R) const
{
	return Model && NvnUi::Has(R, Model->Pointer);
}

// ---- 素材与字体 ---------------------------------------------------------

UTexture2D* SNvnDraftPage::LoadTexture(const FString& Path) const
{
	if (Path.IsEmpty())
	{
		return nullptr;
	}
	if (const TWeakObjectPtr<UTexture2D>* Found = TextureCache.Find(Path))
	{
		return Found->Get();
	}
	UTexture2D* Texture = FImageUtils::ImportFileAsTexture2D(Path);
	if (Texture)
	{
		Texture->AddToRoot();
		RootedTextures.Add(Texture);
	}
	TextureCache.Add(Path, Texture);
	return Texture;
}

FSlateBrush* SNvnDraftPage::GetBrush(const FString& Key, float MarginX, float MarginY, bool bNine) const
{
	const FString CacheKey = bNine
		? FString::Printf(TEXT("%s|%.1f|%.1f"), *Key, MarginX, MarginY)
		: Key;
	if (const TSharedPtr<FSlateBrush>* Found = BrushCache.Find(CacheKey))
	{
		return Found->Get();
	}

	UTexture2D* Texture = Mock ? LoadTexture(Mock->AssetPath(Key)) : nullptr;
	if (!Texture)
	{
		BrushCache.Add(CacheKey, TSharedPtr<FSlateBrush>());
		return nullptr;
	}

	TSharedPtr<FSlateBrush> Brush = MakeShared<FSlateBrush>();
	Brush->SetResourceObject(Texture);
	Brush->SetImageSize(FVector2f(Texture->GetSizeX(), Texture->GetSizeY()));
	Brush->ImageType = ESlateBrushImageType::FullColor;
	Brush->DrawAs = bNine ? ESlateBrushDrawType::Box : ESlateBrushDrawType::Image;
	Brush->Tiling = ESlateBrushTileType::NoTile;
	if (bNine)
	{
		const float U = MarginX / static_cast<float>(FMath::Max(1, Texture->GetSizeX()));
		const float V = MarginY / static_cast<float>(FMath::Max(1, Texture->GetSizeY()));
		Brush->Margin = FMargin(U, V, U, V);
	}
	BrushCache.Add(CacheKey, Brush);
	return Brush.Get();
}

#include "ArenaType.inl"
float SNvnDraftPage::TextWidth(const FString& Value, int32 Size) const
{
	if (!Measure.IsValid())
	{
		return 0.0f;
	}
	return static_cast<float>(Measure->Measure(Value, MakeFont(Size, 0)).X);
}

float SNvnDraftPage::LineHeight(int32 Size, int32 Outline) const
{
	if (!Measure.IsValid())
	{
		return static_cast<float>(Size);
	}
	const uint32 Key = (static_cast<uint32>(Size) << 8) | static_cast<uint32>(FMath::Max(0, Outline));
	if (const float* Found = LineHeightCache.Find(Key))
	{
		return *Found;
	}
	const float Height = static_cast<float>(Measure->Measure(TEXT("国"), MakeFont(Size, Outline)).Y);
	LineHeightCache.Add(Key, Height);
	return Height;
}

// ---- 基础绘制 -----------------------------------------------------------

void SNvnDraftPage::Fill(const FBox2D& R, const FLinearColor& Color) const
{
	// FSlateBoxElement 只保存元素染色，不复制画刷的 TintColor，
	// 所以颜色必须通过 MakeBox 的 InTint 传入，画刷本身保持白色。
	FSlateColorBrush Brush(FLinearColor::White);
	FSlateDrawElement::MakeBox(*Out, NextLayer(),
		Canvas.ToPaintGeometry(FVector2f(R.GetSize()), FSlateLayoutTransform(FVector2f(R.Min))),
		&Brush, ESlateDrawEffect::None, Color);
}

void SNvnDraftPage::Stroke(const FBox2D& R, const FLinearColor& Color, float Width) const
{
	TArray<FVector2f> Points;
	Points.Reserve(5);
	Points.Add(FVector2f(R.Min.X, R.Min.Y));
	Points.Add(FVector2f(R.Max.X, R.Min.Y));
	Points.Add(FVector2f(R.Max.X, R.Max.Y));
	Points.Add(FVector2f(R.Min.X, R.Max.Y));
	Points.Add(FVector2f(R.Min.X, R.Min.Y));
	FSlateDrawElement::MakeLines(*Out, NextLayer(), Canvas.ToPaintGeometry(), Points, ESlateDrawEffect::None, Color, true, Width);
}

void SNvnDraftPage::Line(const FVector2D& A, const FVector2D& B, const FLinearColor& Color, float Width) const
{
	TArray<FVector2f> Points;
	Points.Add(FVector2f(A));
	Points.Add(FVector2f(B));
	FSlateDrawElement::MakeLines(*Out, NextLayer(), Canvas.ToPaintGeometry(), Points, ESlateDrawEffect::None, Color, true, Width);
}

void SNvnDraftPage::RoundedFill(const FBox2D& R, const FLinearColor& FillColor, const FLinearColor& BorderColor, float BorderWidth, float Radius) const
{
	// 同 Fill：填充色走元素染色，描边色与圆角走画刷的 OutlineSettings。
	FSlateRoundedBoxBrush Brush(FLinearColor::White, Radius, BorderColor, BorderWidth);
	FSlateDrawElement::MakeBox(*Out, NextLayer(),
		Canvas.ToPaintGeometry(FVector2f(R.GetSize()), FSlateLayoutTransform(FVector2f(R.Min))),
		&Brush, ESlateDrawEffect::None, FillColor);
}

void SNvnDraftPage::Glyph(const FBox2D& R, bool bPlus, const FLinearColor& Color) const
{
	const FVector2D C = R.GetCenter();
	const float Half = FMath::Max(3.0f, static_cast<float>(R.GetSize().X) * 0.2f);
	Line(C - FVector2D(Half, 0.0), C + FVector2D(Half, 0.0), Color, 2.0f);
	if (bPlus)
	{
		Line(C - FVector2D(0.0, Half), C + FVector2D(0.0, Half), Color, 2.0f);
	}
}

void SNvnDraftPage::Chevron(float X, float BaselineY, float Size, const FLinearColor& Color) const
{
	const float Half = Size * 0.26f;
	const float Top = BaselineY - Size * 0.66f;
	const float Mid = BaselineY - Size * 0.34f;
	Line(FVector2D(X, Top), FVector2D(X + Half, Mid), Color, 2.0f);
	Line(FVector2D(X + Half, Mid), FVector2D(X, BaselineY - Size * 0.02f), Color, 2.0f);
}

void SNvnDraftPage::Image(const FSlateBrush* Brush, const FBox2D& R, const FLinearColor& Tint) const
{
	if (!Brush)
	{
		return;
	}
	FSlateDrawElement::MakeBox(*Out, NextLayer(),
		Canvas.ToPaintGeometry(FVector2f(R.GetSize()), FSlateLayoutTransform(FVector2f(R.Min))),
		Brush, ESlateDrawEffect::None, Tint);
}

bool SNvnDraftPage::Art(const FString& Key, const FBox2D& R, const FLinearColor& Tint) const
{
	FSlateBrush* Brush = GetBrush(Key, 0.0f, 0.0f, false);
	if (!Brush)
	{
		return false;
	}
	Image(Brush, R, Tint);
	return true;
}

bool SNvnDraftPage::ArtNine(const FString& Key, const FBox2D& R, float MarginX, float MarginY, const FLinearColor& Tint) const
{
	FSlateBrush* Brush = GetBrush(Key, MarginX, MarginY, true);
	if (!Brush)
	{
		return false;
	}
	Image(Brush, R, Tint);
	return true;
}


void SNvnDraftPage::RightText(const FString& Value, float RightX, float BaselineY, int32 Size, const FLinearColor& Color, bool bStrong, bool bShadow) const
{
	Text(Value, RightX - TextWidth(Value, Size), BaselineY, Size, Color, false, bStrong, bShadow);
}

void SNvnDraftPage::WrapText(const FString& Value, float X, float Y, float Width, int32 Size, const FLinearColor& Color, int32 Lines, int32 Leading) const
{
	FString Rest = Value;
	int32 Row = 0;
	while (!Rest.IsEmpty() && Row < Lines)
	{
		int32 Cut = FMath::Min(Rest.Len(), 160);
		while (Cut > 1 && TextWidth(Rest.Left(Cut), Size) > Width)
		{
			--Cut;
		}
		FString Piece = Rest.Left(Cut);
		if (Row == Lines - 1 && Cut < Rest.Len())
		{
			while (Piece.Len() > 1 && TextWidth(Piece + TEXT("\u2026"), Size) > Width)
			{
				Piece.LeftChopInline(1);
			}
			Piece += TEXT("\u2026");
		}
		Text(Piece, X, Y + Row * Leading, Size, Color, false, false, false);
		Rest = Rest.Mid(Cut);
		++Row;
	}
}

// ---- 控件（对应 bg3_ui.gd）---------------------------------------------

void SNvnDraftPage::Surface(const FBox2D& R, bool bActive, bool bHot) const
{
	const FLinearColor FillColor = NvnUi::Hex(bActive ? TEXT("392719ef") : (bHot ? TEXT("30241de8") : TEXT("130f0cbe")));
	FLinearColor Accent = NvnUi::Hex(TEXT("e8c78b"));
	Accent.A = bActive ? 0.9f : (bHot ? 0.62f : 0.24f);
	RoundedFill(R, FillColor, Accent, 1.0f, 5.0f);
}

void SNvnDraftPage::Well(const FBox2D& R) const
{
	if (!ArtNine(TEXT("cache:summary_pane"), NvnUi::Grow(R, 5.0f), 64.0f, 55.0f, FLinearColor::White))
	{
		Surface(R, false, false);
	}
}

void SNvnDraftPage::Medal(const FBox2D& R, bool bHot) const
{
	if (!Art(bHot ? TEXT("cache:btn_round_h") : TEXT("cache:btn_round_d"), NvnUi::Grow(R, 3.0f), FLinearColor::White))
	{
		RoundedFill(R, NvnUi::Hex(TEXT("22170f")), NvnUi::Hex(TEXT("ac8650")), 1.5f, static_cast<float>(R.GetSize().X * 0.5));
	}
}

void SNvnDraftPage::Panel(const FBox2D& R) const
{
	const FLinearColor LineColor = Mock->Color(TEXT("LINE"));
	Fill(R, Mock->Color(TEXT("PANEL")));
	Stroke(R, LineColor, 1.2f);
	FLinearColor TopLine = LineColor;
	TopLine.A = 0.75f;
	Line(R.Min, FVector2D(R.Max.X, R.Min.Y), TopLine, 1.5f);
}

void SNvnDraftPage::SkillFrame(const FBox2D& R, const FString& IconKey, bool bActive, bool bHot, bool bLocked) const
{
	Fill(R, NvnUi::Hex(TEXT("090706")));
	Art(TEXT("cache:hotbar_slot_bg"), R, FLinearColor::White);
	if (FSlateBrush* Icon = GetBrush(IconKey, 0.0f, 0.0f, false))
	{
		Image(Icon, NvnUi::Grow(R, -2.0f), bLocked ? NvnUi::Hex(TEXT("8a8380b3")) : FLinearColor::White);
	}
	Art(TEXT("cache:hotbar_slot"), R, FLinearColor::White);
	if (bActive || bHot)
	{
		Stroke(NvnUi::Grow(R, 2.0f), NvnUi::Hex(TEXT("e5af6266")), 3.0f);
	}
	Stroke(R, (bActive || bHot) ? NvnUi::Hex(TEXT("fff1bc")) : NvnUi::Hex(TEXT("856340")), bActive ? 1.3f : 1.0f);
}

void SNvnDraftPage::Shortcut(const FBox2D& R, const FString& Key) const
{
	if (Key.IsEmpty())
	{
		return;
	}
	const int32 Size = Key.Len() > 1 ? 12 : 15;
	const float ValueWidth = TextWidth(Key, Size);
	const float Width = FMath::Max(17.0f, FMath::CeilToFloat(ValueWidth) + 6.0f);
	const FVector2D Pos = R.Min + FVector2D(1.0, 1.0);
	Fill(FBox2D(Pos, Pos + FVector2D(Width, 18.0)), NvnUi::Hex(TEXT("080605d9")));
	Text(Key, static_cast<float>(Pos.X + FMath::RoundToFloat(Width * 0.5f - ValueWidth * 0.5f)), static_cast<float>(Pos.Y + 14.0),
		Size, NvnUi::Hex(TEXT("fff0c3")), false, false, false);
}

void SNvnDraftPage::Portrait(const FBox2D& R, int32 Face, bool bSelected, bool bHot) const
{
	const FBox2D Box = NvnUi::Grow(R, -2.0f);
	Fill(Box, NvnUi::Hex(TEXT("0f0a09")));
	if (FSlateBrush* Brush = GetBrush(FString::Printf(TEXT("portrait:%d"), Face), 0.0f, 0.0f, false))
	{
		const FVector2D ImageSize = Brush->GetImageSize();
		const double Aspect = Box.GetSize().X / FMath::Max(1.0, Box.GetSize().Y);
		const double CropWidth = FMath::Min(ImageSize.X, ImageSize.Y * Aspect);
		FSlateBrush Cropped = *Brush;
		Cropped.SetUVRegion(FBox2D(
			FVector2D((ImageSize.X - CropWidth) * 0.5 / ImageSize.X, 0.0),
			FVector2D((ImageSize.X + CropWidth) * 0.5 / ImageSize.X, 1.0)));
		Image(&Cropped, Box, FLinearColor::White);
	}
	const FLinearColor Tint = NvnUi::Hex(bSelected ? TEXT("fff1cb") : (bHot ? TEXT("edca8c") : TEXT("ab845b")));
	if (!Art(bSelected ? TEXT("cache:portrait_frame_active") : TEXT("cache:portrait_frame_inactive"), NvnUi::Grow(R, 2.0f), Tint))
	{
		Stroke(R, Tint, 1.5f);
	}
}

bool SNvnDraftPage::Button(const FString& Id, const FBox2D& R, const FString& Title, bool bActive, const FLinearColor& Tint, int32 Size, const FString& Style) const
{
	Hit.Add(Id, R);
	const bool bHot = Hot(R);
	(void)Tint; // draft.gd 的 button() 也没有使用 tint 参数

	if (Style == TEXT("stepper"))
	{
		Medal(R, bHot);
	}
	else if (Style == TEXT("text"))
	{
		if (bHot || bActive)
		{
			Art(TEXT("cache:decorated_box"), R, FLinearColor(1.0f, 1.0f, 1.0f, 0.9f));
		}
	}
	else if (Style == TEXT("primary"))
	{
		if (!Art(bHot ? TEXT("cache:btn_next_h") : TEXT("cache:btn_next_d"), R, FLinearColor::White))
		{
			Panel(R);
		}
	}
	else if (Style == TEXT("wing"))
	{
		if (!Art(bHot ? TEXT("cache:btn_normal_h") : TEXT("cache:btn_normal_d"), R, NvnUi::Hex(TEXT("e8c39c"))))
		{
			Panel(R);
		}
	}
	else
	{
		Surface(R, bActive, bHot);
	}

	if (Style == TEXT("stepper"))
	{
		Glyph(R, Title.Contains(TEXT("+")),
			(bHot || bActive) ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("GOLD")));
		return bHot;
	}

	if (!Title.IsEmpty())
	{
		const FLinearColor Color = (bHot || bActive) ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("INK"));
		Text(Title, static_cast<float>(R.GetCenter().X), static_cast<float>(R.GetCenter().Y + Size * 0.34), Size, Color, true, Style != TEXT("stepper"), true);
	}
	return bHot;
}

void SNvnDraftPage::Divider(const FString& Title, float X, float Y, float W) const
{
	const float Cx = X + W * 0.5f;
	const float Gap = Title.Len() * 9.0f + 10.0f;
	const float Span = FMath::Min(61.0f, W * 0.5f - Gap);
	Art(TEXT("cache:decor_header"), NvnUi::Rect(Cx - Gap - Span, Y - 12.0f, Span, 14.0f), FLinearColor::White);
	Art(TEXT("cache:decor_header"), NvnUi::Rect(Cx + Gap, Y - 12.0f, Span, 14.0f), FLinearColor::White);
	Text(Title, Cx, Y, 18, Mock->Color(TEXT("INK")), true, true, true);
}

void SNvnDraftPage::Spell(const FString& Id, int32 Skill, const FString& Key, const FBox2D& R, bool bActive, bool bLocked, const FString& Description) const
{
	Hit.Add(Id, R);
	const bool bHot = Hot(R);
	const FNvnSkill* Entry = Rules->Data().FindSkill(Skill);
	const FString IconKey = Entry ? FString::Printf(TEXT("skill:%s"), *Entry->Key) : FString();
	SkillFrame(R, IconKey, bActive, bHot, bLocked);
	Shortcut(R, Key);
	if (bHot && Entry)
	{
		TipText = Entry->Name + TEXT("    ") + Description;
	}
}

// ---- 页面分区 -----------------------------------------------------------

void SNvnDraftPage::DrawPage() const
{
	const FNvnCard& Card = Model->Card();
	const FNvnStats Stats = Rules->Stats(Card);
	const int32 N = Model->Teams[0].Num();
	const FLinearColor Hue = Model->Side == 0 ? Mock->Color(TEXT("BLUE")) : Mock->Color(TEXT("RED"));

	DrawBackdrop();
	Fill(NvnUi::Rect(0,0,171,810),NvnUi::Hex(TEXT("08090ac8"))); DrawHeader(N);
	DrawSidebar(N);
	DrawCentre(Card);
	RoundedFill(NvnUi::Rect(1034,28,394,751),NvnUi::Hex(TEXT("111116ad")),FLinearColor::Transparent,0,12); DrawSummary(Card, Stats);
	DrawFooter();

	if (Model->Choosing == TEXT("book") || Model->Choosing == TEXT("feat"))
	{
		DrawChoices(Card, Stats, Hue);
	}
	else if (!Model->Choosing.IsEmpty())
	{
		DrawOptions();
	}
}

void SNvnDraftPage::DrawBackdrop() const
{
	// I1: the character is rendered by the game camera.

	if (Preview)
	{
		int32 ArmorIndex = 0;
		TArray<TPair<FString, FString>> ArmorRows;
		if (Model->GearOptions(TEXT("armor"), ArmorRows))
		{
			const FString Current = Model->Equipped(TEXT("armor"));
			for (int32 i = 0; i < ArmorRows.Num(); ++i)
			{
				if (ArmorRows[i].Key == Current)
				{
					ArmorIndex = i;
					break;
				}
			}
		}

		int32 WeaponKind = 0;
		const FString Grip = Model->Grip();
		if (Grip == TEXT("HEAVY"))
		{
			WeaponKind = 1;
		}
		else if (Grip == TEXT("STAFF"))
		{
			WeaponKind = 2;
		}
		else if (Grip == TEXT("DUAL"))
		{
			WeaponKind = 3;
		}
		else if (Grip == TEXT("SHIELD"))
		{
			WeaponKind = 4;
		}

		Preview->DrawPreview(*Out, Canvas, Layer, Mock->PreviewOrigin, Mock->PreviewSize,
			Model->Yaw, Model->Body() == TEXT("M"), ArmorIndex, WeaponKind, !Model->Equipped(TEXT("helmet")).IsEmpty());
	}

	Art(TEXT("cache:mainpanel_vignette"), NvnUi::Rect(-30.0f, -30.0f, 1500.0f, 870.0f), FLinearColor(1.0f, 1.0f, 1.0f, 0.62f));
	Art(TEXT("cache:vignette_left"), NvnUi::Rect(0.0f, 0.0f, 395.0f, 810.0f), FLinearColor::White);
}

void SNvnDraftPage::DrawHeader(int32 N) const
{
	Text(Mock->Text(TEXT("page_title")), 86.0f, 55.0f, 27, Mock->Color(TEXT("INK")), true, true, true);
	Button(TEXT("count:-1"), NvnUi::Rect(19.0f, 74.0f, 28.0f, 28.0f), TEXT("\u2212"), false, Mock->Color(TEXT("GOLD")), 18, TEXT("stepper"));
	Text(NvnUi::Format(Mock->Text(TEXT("count_label")), { FString::FromInt(N), FString::FromInt(N) }), 87.0f, 96.0f, 18, Mock->Color(TEXT("INK")), true, false, true);
	Button(TEXT("count:1"), NvnUi::Rect(128.0f, 74.0f, 28.0f, 28.0f), TEXT("+"), false, Mock->Color(TEXT("GOLD")), 18, TEXT("stepper"));
	Fill(NvnUi::Rect(172.0f, 40.0f, 390.0f, 715.0f), NvnUi::Hex(TEXT("09050394")));
	Art(TEXT("cache:content_pane"), NvnUi::Rect(140.0f, 3.0f, 455.0f, 795.0f), FLinearColor::White);
	Art(TEXT("cache:ico_origin"), NvnUi::Rect(355.0f, 32.0f, 25.0f, 25.0f), FLinearColor::White);
	Text(Mock->Text(TEXT("centre_title")), 367.0f, 91.0f, 26, Mock->Color(TEXT("INK")), true, true, true);
}

void SNvnDraftPage::DrawSidebar(int32 N) const
{
	const FNvnRulesData& Data = Rules->Data();

	for (int32 S = 0; S < 2; ++S)
	{
		const FBox2D Rect = NvnUi::Rect(13.0f + 73.0f * S, 120.0f, 72.0f, 34.0f);
		Hit.Add(FString::Printf(TEXT("side:%d"), S), Rect);
		const bool bSelected = S == Model->Side;
		const FLinearColor Color = S == 0 ? Mock->Color(TEXT("BLUE")) : Mock->Color(TEXT("RED"));
		if (bSelected)
		{
			Line(FVector2D(Rect.Min.X + 14.0, 153.0), FVector2D(Rect.Max.X - 14.0, 153.0), Color, 1.5f);
		}
		Text(S == 0 ? Mock->Text(TEXT("side_blue")) : Mock->Text(TEXT("side_red")),
			static_cast<float>(Rect.GetCenter().X), 144.0f, 18,
			(bSelected || Hot(Rect)) ? Color : Mock->Color(TEXT("INK")), true, true, true);
	}

	const float Step = FMath::Min(94.0f, 510.0f / static_cast<float>(FMath::Max(1, N)));
	for (int32 i = 0; i < N; ++i)
	{
		const float Y = 171.0f + i * Step;
		const FBox2D Row = NvnUi::Rect(12.0f, Y, 150.0f, Step - 4.0f);
		Hit.Add(FString::Printf(TEXT("member:%d"), i), Row);
		const bool bHot = Hot(Row);
		const bool bActive = Model->MemberIndex == i;
		if (!Model->Teams[Model->Side].IsValidIndex(i))
		{
			continue;
		}
		const FNvnCard& Member = Model->Teams[Model->Side][i];
		const float H = FMath::Min(72.0f, Step - 7.0f);
		Portrait(NvnUi::Rect(19.0f, Y, H * 0.77f, H), Member.Face, bActive, bHot);
		if (bActive)
		{
			Art(TEXT("cache:ico_confirm"), NvnUi::Rect(10.0f, Y + H - 24.0f, 29.0f, 29.0f), FLinearColor::White);
		}
		const FString Name = Data.Characters.IsValidIndex(Member.Face) ? Data.Characters[Member.Face].Callsign : FString();
		Text(Name, 84.0f, Y + H * 0.5f - 2.0f, 20, (bActive || bHot) ? Mock->Color(TEXT("INK")) : NvnUi::Hex(TEXT("e6cbaa")), false, true, true);
		const int32 Role = Rules->RoleOf(Member);
		const FString RoleName = Data.RoleNames.IsValidIndex(Role) ? Data.RoleNames[Role] : FString();
		Text(NvnUi::Format(Mock->Text(TEXT("member_sub")), { FString::FromInt(Member.Level), RoleName }), 84.0f, Y + H * 0.5f + 19.0f, 13, Mock->Color(TEXT("DIM")), false, false, true);
		if (Rules->Spare(Member) > 0)
		{
			Art(TEXT("cache:levelup_exclamation"), NvnUi::Rect(130.0f, Y + 3.0f, 17.0f, 24.0f), FLinearColor::White);
		}
	}

	if (Button(TEXT("mirror"), NvnUi::Rect(12.0f, 695.0f, 146.0f, 36.0f), Mock->Text(TEXT("mirror")), false, Mock->Color(TEXT("GOLD")), 16, TEXT("text")))
	{
		TipText = Mock->Text(TEXT("tip_mirror"));
	}
}

void SNvnDraftPage::DrawCentre(const FNvnCard& Card) const
{
	const FNvnRulesData& Data = Rules->Data();
	const int32 Group = FMath::Clamp(Card.Face / 4, 0, Data.Careers.Num() - 1);

	Divider(Mock->Text(TEXT("divider_class")), 205.0f, 172.0f, 325.0f);
	for (int32 i = 0; i < 4; ++i)
	{
		const float Cx = 237.0f + i * 87.0f;
		const FBox2D R = NvnUi::Rect(Cx - 40.0f, 187.0f, 80.0f, 99.0f);
		Hit.Add(FString::Printf(TEXT("face:%d"), i * 4), R);
		const bool bActive = i == Group;
		const bool bHot = Hot(R);
		if (bActive || bHot)
		{
			Art(TEXT("cache:btn_floating_frame"), NvnUi::Rect(Cx - 36.0f, 186.0f, 72.0f, 72.0f), FLinearColor::White);
		}
		if (FSlateBrush* Badge = GetBrush(NvnUi::ClassIcon(i), 0.0f, 0.0f, false))
		{
			Image(Badge, NvnUi::Rect(Cx - 33.0f, 189.0f, 66.0f, 66.0f), (bActive || bHot) ? FLinearColor::White : NvnUi::Hex(TEXT("c2b5a6")));
		}
		const int32 Role = Data.Careers[i].Role;
		const FString RoleName = Data.RoleNames.IsValidIndex(Role) ? Data.RoleNames[Role] : FString();
		Text(RoleName, Cx, 278.0f, 17, bActive ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("INK")), true, true, true);
	}

	Divider(Mock->Text(TEXT("divider_look")), 205.0f, 328.0f, 325.0f);
	for (int32 i = 0; i < 4; ++i)
	{
		const int32 Id = Group * 4 + i;
		const float Cx = 237.0f + i * 87.0f;
		const FBox2D R = NvnUi::Rect(Cx - 37.0f, 351.0f, 74.0f, 121.0f);
		Hit.Add(FString::Printf(TEXT("look:%d"), Id), R);
		const bool bActive = Id == Card.Face;
		Portrait(NvnUi::Rect(Cx - 33.0f, 351.0f, 66.0f, 88.0f), Id, bActive, Hot(R));
		if (!Data.Characters.IsValidIndex(Id))
		{
			continue;
		}
		Text(Data.Characters[Id].Callsign, Cx, 462.0f, 16, bActive ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("INK")), true, true, true);
		// 原型新增：体型标签。原 Godot 界面没有标出体型，这里补一个提示。
		Text(Data.Characters[Id].bMale ? Mock->Text(TEXT("body_male")) : Mock->Text(TEXT("body_female")),
			Cx, 480.0f, 12, Mock->Color(TEXT("DIM")), true, false, false);
	}

	Divider(Mock->Text(TEXT("divider_gear")), 205.0f, 511.0f, 325.0f);
	int32 Row = 0;
	for (const FString& Slot : Model->GearSlots())
	{
		const FBox2D R = NvnUi::Rect(212.0f, 526.0f + Row * 41.0f, 308.0f, 38.0f);
		Hit.Add(TEXT("gear:") + Slot, R);
		const bool bHot = Hot(R);
		if (bHot)
		{
			Art(TEXT("cache:decorated_box"), R, FLinearColor::White);
		}
		const float Baseline = static_cast<float>(R.Min.Y + 26.0);
		Text(Mock->Text(TEXT("gear_cat_") + Slot), 221.0f, Baseline, 16, Mock->Color(TEXT("DIM")), false, true, false);
		const FString Full = Model->GearLabel(Slot);
		RightText(Full.Left(19), 488.0f, Baseline, 15, bHot ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("INK")), false, false);
		Chevron(507.0f, Baseline, 19.0f, Mock->Color(TEXT("GOLD")));
		if (bHot)
		{
			TipText = Full + TEXT("    ") + Mock->Text(TEXT("gear_only_look"));
		}
		++Row;
	}

	Art(TEXT("cache:divider_levelup"), NvnUi::Rect(221.0f, 696.0f, 292.0f, 17.0f), FLinearColor(1.0f, 1.0f, 1.0f, 0.6f));
	Button(TEXT("load"), NvnUi::Rect(209.0f, 717.0f, 147.0f, 37.0f), Mock->Text(TEXT("load")), false, Mock->Color(TEXT("GOLD")), 17, TEXT("text"));
	Button(TEXT("save"), NvnUi::Rect(377.0f, 717.0f, 147.0f, 37.0f), Mock->Text(TEXT("save")), false, Mock->Color(TEXT("GOLD")), 17, TEXT("text"));
}

void SNvnDraftPage::DrawSummary(const FNvnCard& Card, const FNvnStats& Stats) const
{
	const FNvnRulesData& Data = Rules->Data();
	const int32 Group = FMath::Clamp(Card.Face / 4, 0, Data.Careers.Num() - 1);

	if (!Art(TEXT("cache:summary_pane"), NvnUi::Rect(1025.0f, 17.0f, 412.0f, 776.0f), FLinearColor(1.0f, 1.0f, 1.0f, 0.95f)))
	{
		Panel(NvnUi::Rect(1032.0f, 25.0f, 398.0f, 760.0f));
	}
	if (FSlateBrush* Crest = GetBrush(NvnUi::ClassIcon(Group), 0.0f, 0.0f, false))
	{
		Image(Crest, NvnUi::Rect(1187.0f, 34.0f, 88.0f, 88.0f), FLinearColor::White);
	}

	const FString Name = Data.Characters.IsValidIndex(Card.Face) ? Data.Characters[Card.Face].Callsign : FString();
	Text(Name, 1231.0f, 145.0f, 26, Mock->Color(TEXT("INK")), true, true, true);
	Button(TEXT("level:-1"), NvnUi::Rect(1132.0f, 156.0f, 27.0f, 27.0f), TEXT("\u2212"), false, Mock->Color(TEXT("GOLD")), 17, TEXT("stepper"));
	const int32 Role = Stats.Role;
	const FString RoleName = Data.RoleNames.IsValidIndex(Role) ? Data.RoleNames[Role] : FString();
	Text(NvnUi::Format(Mock->Text(TEXT("level_label")), { FString::FromInt(Card.Level), RoleName }), 1231.0f, 176.0f, 18, Mock->Color(TEXT("GOLD_HI")), true, true, true);
	Button(TEXT("level:1"), NvnUi::Rect(1303.0f, 156.0f, 27.0f, 27.0f), TEXT("+"), false, Mock->Color(TEXT("GOLD")), 17, TEXT("stepper"));
	if (Hot(NvnUi::Rect(1128.0f, 153.0f, 210.0f, 33.0f)))
	{
		TipText = Mock->Text(TEXT("tip_level"));
	}

	static const TCHAR* AbilityTipKeys[6] = {
		TEXT("ability_tip_str"), TEXT("ability_tip_dex"), TEXT("ability_tip_con"),
		TEXT("ability_tip_int"), TEXT("ability_tip_wis"), TEXT("ability_tip_cha"),
	};
	const FNvnCareer* Career = Data.FindCareerByRole(Role);
	for (int32 i = 0; i < 6; ++i)
	{
		const float X = 1081.0f + i * 60.0f;
		const bool bPrimary = Career && Career->Primary == i;
		const FString AbilityName = Data.AbilityNames.IsValidIndex(i) ? Data.AbilityNames[i] : FString();
		Text(AbilityName, X, 219.0f, 16, bPrimary ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("DIM")), true, true, true);
		if (bPrimary)
		{
			Art(TEXT("cache:up_arrow_h1"), NvnUi::Rect(X - 12.0f, 184.0f, 24.0f, 24.0f), FLinearColor::White);
		}
		Text(Card.Scores.IsValidIndex(i) ? FString::FromInt(Card.Scores[i]) : FString(), X, 249.0f, 23, Mock->Color(TEXT("INK")), true, true, false);
		Button(FString::Printf(TEXT("minus:%d"), i), NvnUi::Rect(X - 26.0f, 259.0f, 24.0f, 24.0f), TEXT("\u2212"), false, Mock->Color(TEXT("GOLD")), 15, TEXT("stepper"));
		Button(FString::Printf(TEXT("plus:%d"), i), NvnUi::Rect(X + 2.0f, 259.0f, 24.0f, 24.0f), TEXT("+"), false, Mock->Color(TEXT("GOLD")), 15, TEXT("stepper"));
		if (Hot(NvnUi::Rect(X - 28.0f, 198.0f, 56.0f, 88.0f)) && Stats.Mods.IsValidIndex(i))
		{
			TipText = FString::Printf(TEXT("%s调整值  %+d    "), *AbilityName, Stats.Mods[i]) + Mock->Text(AbilityTipKeys[i]);
		}
	}

	const int32 Spare = Rules->Spare(Card);
	Text(NvnUi::Format(Mock->Text(TEXT("spare_points")), { FString::FromInt(Spare) }), 1231.0f, 306.0f, 14, Spare > 0 ? Mock->Color(TEXT("GOLD_HI")) : Mock->Color(TEXT("DIM")), true, true, false);
	Art(TEXT("cache:divider_levelup"), NvnUi::Rect(1076.0f, 312.0f, 310.0f, 17.0f), FLinearColor::White);

	const int32 Weapon = Career ? Career->Weapon : 0;
	const FString Values[4] = {
		FString::FromInt(Stats.Hp),
		FString::FromInt(Stats.Ac),
		NvnUi::Signed(Stats.Bonus),
		FString::Printf(TEXT("1d%d%+d"), Weapon, Stats.ModMain),
	};
	const FString Labels[4] = {
		Mock->Text(TEXT("derived_hp")), Mock->Text(TEXT("derived_ac")),
		Mock->Text(TEXT("derived_hit")), Mock->Text(TEXT("derived_dmg")),
	};
	for (int32 i = 0; i < 4; ++i)
	{
		const float X = 1096.0f + i * 90.0f;
		Text(Labels[i], X, 351.0f, 15, Mock->Color(TEXT("DIM")), true, true, true);
		Text(Values[i], X, 374.0f, 17, Mock->Color(TEXT("INK")), true, true, false);
	}
	if (Hot(NvnUi::Rect(1050.0f, 330.0f, 360.0f, 50.0f)))
	{
		TipText = NvnUi::Format(Mock->Text(TEXT("derived_tip")), {
			NvnUi::Signed(Stats.Bab),
			NvnUi::Signed(Stats.Saves.IsValidIndex(0) ? Stats.Saves[0] : 0),
			NvnUi::Signed(Stats.Saves.IsValidIndex(1) ? Stats.Saves[1] : 0),
			NvnUi::Signed(Stats.Saves.IsValidIndex(2) ? Stats.Saves[2] : 0),
			Rules->CritInterval(Stats.Crit),
		});
	}

	DrawTree(Card, Stats);
}

void SNvnDraftPage::DrawTree(const FNvnCard& Card, const FNvnStats& Stats) const
{
	const FNvnRulesData& Data = Rules->Data();
	const int32 Role = Stats.Role;
	const FString RoleKey = Data.RoleKeys.IsValidIndex(Role) ? Data.RoleKeys[Role].ToLower() : FString();
	const int32 MageRole = Data.RoleOfRoleKey(TEXT("MAGE"));
	const int32 MutantBranch = Data.RoleOfBranchKey(TEXT("MUTANT"));
	const int32 SlayerBranch = Data.RoleOfBranchKey(TEXT("SLAYER"));

	if (Button(TEXT("race"), NvnUi::Rect(1058.0f, 388.0f, 114.0f, 33.0f),
		Data.Races.IsValidIndex(Card.Race) ? Data.Races[Card.Race] : FString(), false, Mock->Color(TEXT("GOLD")), 16, TEXT("text")))
	{
		TipText = Mock->Text(TEXT("tip_race"));
	}
	Chevron(1150.0f, 410.0f, 16.0f, Mock->Color(TEXT("GOLD")));
	Text(Mock->Text(TEXT("feature_") + RoleKey), 1339.0f, 410.0f, 16, Mock->Color(TEXT("GOLD")), true, true, true);
	if (Hot(NvnUi::Rect(1268.0f, 387.0f, 139.0f, 34.0f)))
	{
		TipText = Mock->Text(TEXT("tip_feature_") + RoleKey);
	}

	if (const FNvnCareer* Career = Data.FindCareerByRole(Role))
	{
		const float W = (Card.Branch == MutantBranch || Card.Branch == SlayerBranch) ? 111.0f : 167.0f;
		for (int32 i = 0; i < Career->Branches.Num(); ++i)
		{
			const FNvnBranch& Branch = Career->Branches[i];
			if (Button(FString::Printf(TEXT("branch:%d"), Branch.Id), NvnUi::Rect(1060.0f + i * (W + 6.0f), 430.0f, W, 35.0f),
				Branch.Name, Card.Branch == Branch.Id, Mock->Color(TEXT("GOLD")), 16, TEXT("slot")))
			{
				TipText = Branch.Trait;
			}
		}
	}

	if (Card.Branch == MutantBranch)
	{
		if (Button(TEXT("agent"), NvnUi::Rect(1294.0f, 430.0f, 111.0f, 35.0f),
			Mock->Text(TEXT("branch_agent")) + (Data.AbilityNames.IsValidIndex(Card.Agent) ? Data.AbilityNames[Card.Agent] : FString()),
			false, Mock->Color(TEXT("GOLD")), 14, TEXT("slot")))
		{
			TipText = Mock->Text(TEXT("tip_agent"));
		}
	}
	else if (Card.Branch == SlayerBranch)
	{
		if (Button(TEXT("prey"), NvnUi::Rect(1294.0f, 430.0f, 111.0f, 35.0f),
			Mock->Text(TEXT("branch_prey")) + (Data.Races.IsValidIndex(Card.Prey) ? Data.Races[Card.Prey] : FString()),
			false, Mock->Color(TEXT("GOLD")), 14, TEXT("slot")))
		{
			TipText = Mock->Text(TEXT("tip_prey"));
		}
	}

	const FNvnBranch* Branch = Data.FindBranch(Card.Branch);
	const FString TraitText = (Card.Level < 2 ? Mock->Text(TEXT("prefix_preselect")) : FString()) + (Branch ? Branch->Trait : FString());
	WrapText(TraitText, 1062.0f, 487.0f, 340.0f, 13, Mock->Color(TEXT("DIM")), 2, 16);

	Divider(Mock->Text(TEXT("divider_skills")), 1050.0f, 531.0f, 362.0f);
	const int32 Unlock[4] = {
		Role == MageRole ? 1 : 3, Role == MageRole ? 1 : 3, Role == MageRole ? 3 : 5, Role == MageRole ? 5 : 5,
	};
	for (int32 i = 0; i < 4; ++i)
	{
		if (!Card.Skills.IsValidIndex(i) || !Data.Hotkeys.IsValidIndex(i))
		{
			continue;
		}
		const int32 Skill = Card.Skills[i];
		const bool bLocked = Card.Level < Unlock[i];
		const FBox2D R = NvnUi::Rect(1097.0f + i * 72.0f, 546.0f, 52.0f, 52.0f);
		Spell(FString::Printf(TEXT("slot:%d"), i), Skill, Data.Hotkeys[i], R, Model->Slot == i, bLocked, Rules->DescribeSkill(Skill, Card.Level, Stats.ModMain));
		if (bLocked)
		{
			Text(FString::Printf(TEXT("%d级"), Unlock[i]), static_cast<float>(R.GetCenter().X), 593.0f, 12, Mock->Color(TEXT("INK")), true, false, true);
		}
	}

	Divider(Mock->Text(TEXT("divider_feats")), 1050.0f, 637.0f, 362.0f);
	for (int32 i = 0; i < 3; ++i)
	{
		if (!Card.Feats.IsValidIndex(i))
		{
			continue;
		}
		const int32 Feat = Card.Feats[i];
		const int32 Lv = 2 + i * 2;
		const FBox2D R = NvnUi::Rect(1058.0f + i * 117.0f, 649.0f, 111.0f, 53.0f);
		Hit.Add(FString::Printf(TEXT("feat:%d"), i), R);
		const bool bHot = Hot(R);
		if (bHot)
		{
			Art(TEXT("cache:decorated_box"), R, FLinearColor::White);
		}
		const FNvnFeat* Entry = Data.Feats.IsValidIndex(Feat) ? &Data.Feats[Feat] : nullptr;
		Text(Entry ? Entry->Name : FString(), static_cast<float>(R.GetCenter().X), 670.0f, 16,
			(Card.Level >= Lv || bHot) ? Mock->Color(TEXT("INK")) : Mock->Color(TEXT("DIM")), true, true, true);
		Text(FString::Printf(TEXT("%d 级"), Lv), static_cast<float>(R.GetCenter().X), 692.0f, 12,
			Card.Level >= Lv ? Mock->Color(TEXT("GOLD")) : Mock->Color(TEXT("DIM")), true, true, false);
		if (bHot && Entry)
		{
			TipText = Entry->Hint + Mock->Text(TEXT("tip_feat_suffix"));
		}
	}

	if (Role == MageRole)
	{
		if (Button(TEXT("book"), NvnUi::Rect(1055.0f, 713.0f, 117.0f, 45.0f), Mock->Text(TEXT("book_button")), false, Mock->Color(TEXT("GOLD")), 15, TEXT("text")))
		{
			TipText = Mock->Text(TEXT("tip_book"));
		}
		for (int32 i = 0; i < 4; ++i)
		{
			if (!Data.Book.IsValidIndex(i) || !Card.Book.IsValidIndex(i) || !Data.Hotkeys.IsValidIndex(i))
			{
				continue;
			}
			const FNvnBookRow& Row = Data.Book[i];
			if (!Row.Skills.IsValidIndex(Card.Book[i]) || !Data.Hotkeys.IsValidIndex(Card.Book[i]))
			{
				continue;
			}
			const int32 Skill = Row.Skills[Card.Book[i]];
			const FString Key = TEXT("F") + Data.Hotkeys[i] + Data.Hotkeys[Card.Book[i]];
			Spell(FString::Printf(TEXT("book:%d"), i), Skill, Key, NvnUi::Rect(1176.0f + i * 59.0f, 713.0f, 47.0f, 47.0f),
				false, Card.Level < Row.Level, Rules->DescribeSkill(Skill, Card.Level, Stats.ModMain));
		}
	}
	else
	{
		Text(Mock->Text(TEXT("non_mage_hint")), 1231.0f, 743.0f, 14, Mock->Color(TEXT("DIM")), true, true, false);
	}
}

void SNvnDraftPage::DrawFooter() const
{
	if (Button(TEXT("reset"), NvnUi::Rect(590.0f, 740.0f, 191.0f, 44.0f), Mock->Text(TEXT("reset")), false, Mock->Color(TEXT("GOLD")), 18, TEXT("wing")))
	{
		TipText = Mock->Text(TEXT("tip_reset"));
	}
	Button(TEXT("play"), NvnUi::Rect(781.0f, 740.0f, 209.0f, 44.0f), Mock->Text(TEXT("play")), false, Mock->Color(TEXT("GOLD")), 20, TEXT("primary"));

	const FString Copy = !TipText.IsEmpty() ? TipText : Model->Notice;
	if (!Copy.IsEmpty())
	{
		Well(NvnUi::Rect(573.0f, 635.0f, 444.0f, 94.0f));
		WrapText(Copy, 595.0f, 668.0f, 397.0f, 15, Mock->Color(TEXT("INK")), 3, 20);
	}
	else if (!Model->bTurning && NvnUi::Has(FBox2D(Mock->PreviewOrigin, Mock->PreviewOrigin + Mock->PreviewSize), Model->Pointer))
	{
		Text(Mock->Text(TEXT("drag_hint")), 950.0f, 712.0f, 14, Mock->Color(TEXT("INK")), true, false, true);
	}
}

void SNvnDraftPage::DrawChoices(const FNvnCard& Card, const FNvnStats& Stats, const FLinearColor& Hue) const
{
	const FNvnRulesData& Data = Rules->Data();
	Hit.Empty();
	Fill(NvnUi::Rect(0.0f, 0.0f, NvnUi::CanvasW, NvnUi::CanvasH), FLinearColor(0.01f, 0.015f, 0.02f, 0.62f));

	if (Model->Choosing == TEXT("feat"))
	{
		Well(NvnUi::Rect(270.0f, 128.0f, 900.0f, 534.0f));
		Text(NvnUi::Format(Mock->Text(TEXT("feat_modal_title")), { FString::FromInt(2 + 2 * Model->Slot) }), 720.0f, 174.0f, 24, Mock->Color(TEXT("GOLD_HI")), true, true, true);
		Text(Mock->Text(TEXT("feat_subtitle")), 720.0f, 206.0f, 14, Mock->Color(TEXT("DIM")), true, true, false);
		for (int32 i = 0; i < Data.Feats.Num(); ++i)
		{
			const float X = 310.0f + (i % 2) * 412.0f;
			const float Y = 228.0f + (i / 2) * 74.0f;
			const FBox2D R = NvnUi::Rect(X, Y, 398.0f, 66.0f);
			const int32 Pos = Card.Feats.IndexOfByKey(i);
			Button(FString::Printf(TEXT("learn:%d"), i), R, FString(), Pos == Model->Slot, Hue, 13, TEXT("slot"));
			Text(Data.Feats[i].Name, X + 16.0f, Y + 26.0f, 16, Mock->Color(TEXT("INK")), false, true, false);
			if (Pos >= 0)
			{
				RightText(FString::Printf(TEXT("%d 级"), 2 + 2 * Pos), X + 382.0f, Y + 26.0f, 13, Mock->Color(TEXT("GOLD_HI")), true, false);
			}
			Text(Data.Feats[i].Hint.Left(30), X + 16.0f, Y + 51.0f, 12, Mock->Color(TEXT("DIM")), false, false, false);
		}
		Button(TEXT("close"), NvnUi::Rect(614.0f, 577.0f, 212.0f, 43.0f), Mock->Text(TEXT("done")), false, Mock->Color(TEXT("GOLD")), 18, TEXT("primary"));
		return;
	}

	Well(NvnUi::Rect(414.0f, 85.0f, 612.0f, 644.0f));
	Art(TEXT("cache:class_wizard"), NvnUi::Rect(684.0f, 97.0f, 72.0f, 72.0f), FLinearColor::White);
	Divider(Mock->Text(TEXT("divider_book")), 460.0f, 190.0f, 520.0f);
	Text(Mock->Text(TEXT("book_subtitle")), 720.0f, 221.0f, 14, Mock->Color(TEXT("DIM")), true, true, false);

	FString Info;
	for (int32 i = 0; i < 4; ++i)
	{
		if (!Data.Book.IsValidIndex(i) || !Data.Hotkeys.IsValidIndex(i))
		{
			continue;
		}
		const FNvnBookRow& Row = Data.Book[i];
		const float Y = 252.0f + i * 84.0f;
		Text(NvnUi::Format(Mock->Text(TEXT("book_row_label")), { Data.Hotkeys[i], FString::FromInt(Row.Level) }),
			481.0f, Y + 43.0f, 15, Card.Level >= Row.Level ? Hue : Mock->Color(TEXT("DIM")), false, false, false);
		for (int32 j = 0; j < 4; ++j)
		{
			if (!Row.Skills.IsValidIndex(j) || !Data.Hotkeys.IsValidIndex(j))
			{
				continue;
			}
			const int32 Skill = Row.Skills[j];
			const FBox2D R = NvnUi::Rect(582.0f + j * 98.0f, Y, 70.0f, 70.0f);
			Spell(FString::Printf(TEXT("prepare:%d:%d"), i, j), Skill, TEXT("F") + Data.Hotkeys[i] + Data.Hotkeys[j], R,
				Card.Book.IsValidIndex(i) && Card.Book[i] == j, Card.Level < Row.Level, Rules->DescribeSkill(Skill, Card.Level, Stats.ModMain));
			if (Hot(R))
			{
				Info = TipText;
			}
		}
	}
	if (!Info.IsEmpty())
	{
		WrapText(Info, 454.0f, 609.0f, 536.0f, 14, Mock->Color(TEXT("INK")), 3, 18);
	}
	else
	{
		Art(TEXT("cache:divider_levelup"), NvnUi::Rect(533.0f, 611.0f, 374.0f, 24.0f), FLinearColor::White);
	}
	Button(TEXT("close"), NvnUi::Rect(614.0f, 660.0f, 212.0f, 43.0f), Mock->Text(TEXT("done")), false, Mock->Color(TEXT("GOLD")), 18, TEXT("primary"));
}

void SNvnDraftPage::DrawOptions() const
{
	Hit.Empty();
	TArray<TPair<FString, FString>> Rows;
	if (!Model->GearOptions(Model->Choosing, Rows))
	{
		Rows.Reset();
	}

	const int32 Total = FMath::CeilToInt(Rows.Num() / 12.0f);
	Fill(NvnUi::Rect(0.0f, 0.0f, NvnUi::CanvasW, NvnUi::CanvasH), FLinearColor(0.01f, 0.015f, 0.02f, 0.60f));
	const int32 Height = 160 + 57 * FMath::Min(6, FMath::CeilToInt(Rows.Num() / 2.0f));
	const int32 Top = (810 - Height) / 2;

	Well(NvnUi::Rect(324.0f, static_cast<float>(Top - 10), 792.0f, static_cast<float>(Height + 20)));
	Text(Mock->Text(TEXT("gear_title")), 366.0f, static_cast<float>(Top + 45), 22, Mock->Color(TEXT("GOLD_HI")), false, true, false);
	Text(Mock->Text(TEXT("gear_subtitle")), 490.0f, static_cast<float>(Top + 44), 14, Mock->Color(TEXT("DIM")), false, false, false);
	Button(TEXT("close"), NvnUi::Rect(994.0f, static_cast<float>(Top + 17), 82.0f, 38.0f), Mock->Text(TEXT("close")), false, Mock->Color(TEXT("GOLD")), 14, TEXT("pill"));

	const FString Current = Model->Equipped(Model->Choosing);
	for (int32 i = Model->Page * 12; i < FMath::Min(Rows.Num(), Model->Page * 12 + 12); ++i)
	{
		const float X = 360.0f + (i % 2) * 362.0f;
		const float Y = static_cast<float>(Top + 76 + ((i % 12) / 2) * 57);
		const FString Name = Rows[i].Value;
		const bool bHot = Button(FString::Printf(TEXT("equip:%d"), i), NvnUi::Rect(X, Y, 352.0f, 49.0f), Name.Left(30),
			Rows[i].Key == Current, Mock->Color(TEXT("GOLD")), 14, TEXT("slot"));
		if (bHot && Name.Len() > 30)
		{
			Text(Name, 365.0f, static_cast<float>(Top + Height - 66), 13, Mock->Color(TEXT("INK")), false, false, false);
		}
	}

	if (Total <= 1)
	{
		return;
	}
	if (Model->Page > 0)
	{
		Button(TEXT("page:-1"), NvnUi::Rect(562.0f, static_cast<float>(Top + Height - 58), 95.0f, 38.0f), Mock->Text(TEXT("page_prev")), false, Mock->Color(TEXT("GOLD")), 14, TEXT("pill"));
	}
	Text(FString::Printf(TEXT("%d / %d"), Model->Page + 1, Total), 720.0f, static_cast<float>(Top + Height - 32), 15, Mock->Color(TEXT("DIM")), true, true, false);
	if (Model->Page + 1 < Total)
	{
		Button(TEXT("page:1"), NvnUi::Rect(782.0f, static_cast<float>(Top + Height - 58), 95.0f, 38.0f), Mock->Text(TEXT("page_next")), false, Mock->Color(TEXT("GOLD")), 14, TEXT("pill"));
	}
}

// ---- 绘制入口与输入 -----------------------------------------------------

int32 SNvnDraftPage::OnPaint(const FPaintArgs& Args, const FGeometry& AllottedGeometry, const FSlateRect& MyCullingRect,
	FSlateWindowElementList& OutDrawElements, int32 LayerId, const FWidgetStyle& InWidgetStyle, bool bParentEnabled) const
{
	const FVector2D Local = AllottedGeometry.GetLocalSize();
	const float Scale = FMath::Max(0.05f, static_cast<float>(FMath::Min(Local.X / NvnUi::CanvasW, Local.Y / NvnUi::CanvasH)));
	const FVector2f Origin(
		static_cast<float>((Local.X - NvnUi::CanvasW * Scale) * 0.5),
		static_cast<float>((Local.Y - NvnUi::CanvasH * Scale) * 0.5));

	Canvas = AllottedGeometry.MakeChild(FVector2f(NvnUi::CanvasW, NvnUi::CanvasH), FSlateLayoutTransform(Scale, Origin));
	bHasGeometry = true;
	Out = &OutDrawElements;
	Layer = LayerId;
	PaintedCount = 0;
	Hit.Empty();
	TipText.Empty();



	if (!ErrorText.IsEmpty() || !Rules || !Mock || !Model)
	{
		Text(ErrorText.IsEmpty() ? TEXT("配队页未初始化。") : ErrorText, 720.0f, 400.0f, 20,
			Mock ? Mock->Color(TEXT("GOLD")) : FLinearColor::Yellow, true, true, true);
		Out = nullptr;
		return Layer + 1;
	}

	DrawPage();
	Out = nullptr;
	return Layer + 1;
}

FReply SNvnDraftPage::OnMouseButtonDown(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent)
{
	if (!Model || !Mock || MouseEvent.GetEffectingButton() != EKeys::LeftMouseButton)
	{
		return FReply::Unhandled();
	}

	const FVector2D Point = ToDesign(MyGeometry, FVector2D(MouseEvent.GetScreenSpacePosition()));
	Model->Pointer = Point;

	for (const TPair<FString, FBox2D>& Pair : Hit)
	{
		if (NvnUi::Has(Pair.Value, Point))
		{
			Model->Choose(Pair.Key);
			Invalidate(EInvalidateWidgetReason::Paint);
			return FReply::Handled();
		}
	}

	Model->bTurning = Model->Choosing.IsEmpty()
		&& NvnUi::Has(FBox2D(Mock->PreviewOrigin, Mock->PreviewOrigin + Mock->PreviewSize), Point);
	Invalidate(EInvalidateWidgetReason::Paint);
	if (Model->bTurning)
	{
		return FReply::Handled().CaptureMouse(AsShared());
	}
	return FReply::Handled();
}

FReply SNvnDraftPage::OnMouseButtonUp(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent)
{
	if (!Model || MouseEvent.GetEffectingButton() != EKeys::LeftMouseButton)
	{
		return FReply::Unhandled();
	}
	Model->bTurning = false;
	Invalidate(EInvalidateWidgetReason::Paint);
	return FReply::Handled().ReleaseMouseCapture();
}

FReply SNvnDraftPage::OnMouseMove(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent)
{
	if (!Model)
	{
		return FReply::Unhandled();
	}
	const FVector2D Point = ToDesign(MyGeometry, FVector2D(MouseEvent.GetScreenSpacePosition()));
	if (Model->bTurning)
	{
		Model->Yaw -= static_cast<float>((Point.X - Model->Pointer.X) * 0.012);
	}
	Model->Pointer = Point;
	Invalidate(EInvalidateWidgetReason::Paint);
	return FReply::Handled();
}

void SNvnDraftPage::OnMouseLeave(const FPointerEvent& MouseEvent)
{
	if (Model)
	{
		Model->Pointer = FVector2D(-1.0, -1.0);
		Model->bTurning = false;
		Invalidate(EInvalidateWidgetReason::Paint);
	}
	SLeafWidget::OnMouseLeave(MouseEvent);
}

FReply SNvnDraftPage::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	if (!Model || !Rules || InKeyEvent.IsRepeat() || InKeyEvent.IsAltDown())
	{
		return FReply::Unhandled();
	}

	const FKey Key = InKeyEvent.GetKey();
	if (!Model->Choosing.IsEmpty())
	{
		if (Key == EKeys::Escape)
		{
			Model->Choose(TEXT("close"));
			Invalidate(EInvalidateWidgetReason::Paint);
		}
		return FReply::Handled();
	}

	const FNvnRulesData& Data = Rules->Data();
	const FNvnCard& Card = Model->Card();
	if (Key == EKeys::F && Rules->RoleOf(Card) == Data.RoleOfRoleKey(TEXT("MAGE")))
	{
		Model->Choose(TEXT("book"));
	}
	else
	{
		const int32 Index = Data.Hotkeys.IndexOfByKey(Key.GetFName().ToString());
		if (Index >= 0 && Index < Card.Skills.Num())
		{
			Model->Choose(FString::Printf(TEXT("slot:%d"), Index));
		}
	}
	if (Key == EKeys::Enter)
	{
		Model->Choose(TEXT("play"));
	}
	Invalidate(EInvalidateWidgetReason::Paint);
	return FReply::Handled();
}
