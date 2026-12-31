#pragma once

#include "CoreMinimal.h"
#include "NvnDraftTypes.h"
#include "Widgets/SLeafWidget.h"

class FNvnDraftModel;
class FNvnSnapshotRules;
struct FNvnMockData;
class INvnGearCatalog;
class INvnPreviewRenderer;
struct FCompositeFont;
class FSlateFontMeasure;
struct FSlateBrush;
class UTexture2D;

/** Current career roster. */
class SNvnDraftPage : public SLeafWidget
{
public:
	SLATE_BEGIN_ARGS(SNvnDraftPage) {}
		SLATE_ARGUMENT(const FNvnSnapshotRules*, Rules)
		SLATE_ARGUMENT(const FNvnMockData*, Mock)
		SLATE_ARGUMENT(FNvnDraftModel*, Model)
		SLATE_ARGUMENT(const INvnGearCatalog*, Gear)
		SLATE_ARGUMENT(const INvnPreviewRenderer*, Preview)
		SLATE_ARGUMENT(FString, InitError)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	virtual ~SNvnDraftPage() override;

	virtual FVector2D ComputeDesiredSize(float LayoutScaleMultiplier) const override;
	virtual int32 OnPaint(const FPaintArgs& Args, const FGeometry& AllottedGeometry, const FSlateRect& MyCullingRect,
		FSlateWindowElementList& OutDrawElements, int32 LayerId, const FWidgetStyle& InWidgetStyle, bool bParentEnabled) const override;

	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual FReply OnMouseButtonDown(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent) override;
	virtual FReply OnMouseButtonUp(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent) override;
	virtual FReply OnMouseMove(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent) override;
	virtual void OnMouseLeave(const FPointerEvent& MouseEvent) override;
	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;

	/** 最近一次绘制生成的按钮命中表（设计坐标）。 */
	const TMap<FString, FBox2D>& Buttons() const { return Hit; }
	bool FindButton(const FString& Id, FBox2D& OutBox) const;
	/** 最近一次绘制使用的画布几何，可把设计坐标换算成屏幕坐标。 */
	const FGeometry& CanvasGeometry() const { return Canvas; }
	bool HasGeometry() const { return bHasGeometry; }
	const FString& Error() const { return ErrorText; }
	const FString& Tip() const { return TipText; }
	int32 PaintedElements() const { return PaintedCount; }


    FSlateBrush* IconFor(const FString& Key) const {return GetBrush(Key,0,0,false);}
    FSlateFontInfo FontFor(int32 Size,bool Bold=false,int32 Outline=0) const;
    FSlateFontInfo SongFont(int32 Size) const;
private:
	// ---- 绘制上下文（OnPaint 期间有效）--------------------------------
	mutable FSlateWindowElementList* Out = nullptr;
	mutable FGeometry Canvas;
	mutable int32 Layer = 0;
	mutable int32 PaintedCount = 0;
	mutable TMap<FString, FBox2D> Hit;
	mutable FString TipText;
	mutable bool bHasGeometry = false;

	int32 NextLayer() const
	{
		++PaintedCount;
		return ++Layer;
	}

	// ---- 基础绘制 ------------------------------------------------------
	void Fill(const FBox2D& R, const FLinearColor& Color) const;
	void Stroke(const FBox2D& R, const FLinearColor& Color, float Width) const;
	void Line(const FVector2D& A, const FVector2D& B, const FLinearColor& Color, float Width) const;
	/** 步进按钮的加减号，用矢量线条绘制（引擎字体缺少 U+2212）。 */
	void Glyph(const FBox2D& R, bool bPlus, const FLinearColor& Color) const;
	/** 右箭头，用矢量线条绘制（引擎字体缺少 U+203A）。 */
	void Chevron(float X, float BaselineY, float Size, const FLinearColor& Color) const;
	void RoundedFill(const FBox2D& R, const FLinearColor& FillColor, const FLinearColor& BorderColor, float BorderWidth, float Radius) const;
	void Image(const FSlateBrush* Brush, const FBox2D& R, const FLinearColor& Tint) const;
	bool Art(const FString& Key, const FBox2D& R, const FLinearColor& Tint) const;
	bool ArtNine(const FString& Key, const FBox2D& R, float MarginX, float MarginY, const FLinearColor& Tint) const;
	void Text(const FString& Value, float X, float BaselineY, int32 Size, const FLinearColor& Color, bool bCentered, bool bStrong, bool bShadow) const;
	void RightText(const FString& Value, float RightX, float BaselineY, int32 Size, const FLinearColor& Color, bool bStrong, bool bShadow) const;
	void WrapText(const FString& Value, float X, float Y, float Width, int32 Size, const FLinearColor& Color, int32 Lines, int32 Leading) const;
	float TextWidth(const FString& Value, int32 Size) const;
	/** 单行文本的行高（按字号与描边缓存）。 */
	float LineHeight(int32 Size, int32 Outline) const;
	FSlateFontInfo MakeFont(int32 Size, int32 Outline) const;
	FSlateBrush* GetBrush(const FString& Key, float MarginX, float MarginY, bool bNine) const;
	UTexture2D* LoadTexture(const FString& Path) const;

	// ---- 控件（对应 bg3_ui.gd）----------------------------------------
	void Surface(const FBox2D& R, bool bActive, bool bHot) const;
	void Well(const FBox2D& R) const;
	void Medal(const FBox2D& R, bool bHot) const;
	void Panel(const FBox2D& R) const;
	void SkillFrame(const FBox2D& R, const FString& IconKey, bool bActive, bool bHot, bool bLocked) const;
	void Shortcut(const FBox2D& R, const FString& Key) const;
	void Portrait(const FBox2D& R, int32 Face, bool bSelected, bool bHot) const;
	bool Button(const FString& Id, const FBox2D& R, const FString& Title, bool bActive, const FLinearColor& Tint, int32 Size, const FString& Style) const;
	void Divider(const FString& Title, float X, float Y, float W) const;
	void Spell(const FString& Id, int32 Skill, const FString& Key, const FBox2D& R, bool bActive, bool bLocked, const FString& Description) const;

	// ---- 页面分区（对应 draft.gd 的各个 _draw 分函数）-----------------
	void DrawPage() const;
	void DrawBackdrop() const;
	void DrawHeader(int32 N) const;
	void DrawSidebar(int32 N) const;
	void DrawCentre(const FNvnCard& Card) const;
	void DrawSummary(const FNvnCard& Card, const FNvnStats& Stats) const;
	void DrawTree(const FNvnCard& Card, const FNvnStats& Stats) const;
	void DrawFooter() const;
	void DrawChoices(const FNvnCard& Card, const FNvnStats& Stats, const FLinearColor& Hue) const;
	void DrawOptions() const;

	FVector2D ToDesign(const FGeometry& MyGeometry, const FVector2D& Screen) const;
	bool Hot(const FBox2D& R) const;
	FLinearColor Hex(const TCHAR* Value) const;

	const FNvnSnapshotRules* Rules = nullptr;
	const FNvnMockData* Mock = nullptr;
	FNvnDraftModel* Model = nullptr;
	const INvnGearCatalog* Gear = nullptr;
	const INvnPreviewRenderer* Preview = nullptr;

	TSharedPtr<const FCompositeFont> Font;
	TSharedPtr<FSlateFontMeasure> Measure;
	mutable TMap<FString, TSharedPtr<FSlateBrush>> BrushCache;
	mutable TMap<uint32, float> LineHeightCache;
	mutable TMap<FString, TWeakObjectPtr<UTexture2D>> TextureCache;
	mutable TArray<UTexture2D*> RootedTextures;
	FString ErrorText;
};
