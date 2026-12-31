// Included by the isolated copy of NvnDraftPage.cpp. Use system fonts without
// copying or redistributing them. The 1440-wide UI describes type in pixels.
namespace ArenaType {
static TSharedPtr<const FCompositeFont> Load(const TCHAR *File, TSharedPtr<const FCompositeFont> Fallback) {
    FString Path = FPlatformMisc::GetEnvironmentVariable(TEXT("WINDIR")) / TEXT("Fonts") / File;
    if (!FPaths::FileExists(Path))
        return Fallback;
    return MakeShared<FCompositeFont>(FName(File), Path, EFontHinting::Default, EFontLoadingPolicy::LazyLoad);
}
static FSlateFontInfo Face(TSharedPtr<const FCompositeFont> Typeface, int Size, int Outline) {
    const FFontOutlineSettings Shadow(Outline, FLinearColor(.002f, .003f, .005f, .87f));
    return FSlateFontInfo(Typeface, Size * .75f, NAME_None, Shadow);
}
} // namespace ArenaType
FSlateFontInfo SNvnDraftPage::FontFor(int Size, bool Bold, int Outline) const {
    static auto Regular = ArenaType::Load(TEXT("msyh.ttc"), Font);
    static auto Heavy = ArenaType::Load(TEXT("msyhbd.ttc"), Regular);
    return ArenaType::Face(Bold ? Heavy : Regular, Size, Outline);
}
FSlateFontInfo SNvnDraftPage::SongFont(int32 Size) const {
    static auto Song = ArenaType::Load(TEXT("simsun.ttc"), Font);
    return ArenaType::Face(Song, Size, 0);
}
FSlateFontInfo SNvnDraftPage::MakeFont(int32 Size, int32 Outline) const {
    return FontFor(Size, false, Outline);
}
void SNvnDraftPage::Text(const FString &Value, float X, float BaselineY, int32 Size, const FLinearColor &Color,
                         bool Center, bool Strong, bool Shadow) const {
    if (Value.IsEmpty() || !Measure)
        return;
    const bool Serif = Strong && Size >= 16 && !Value.IsNumeric();
    auto Info = Serif ? SongFont(Size) : FontFor(Size, Strong && Size >= 20, 0);
    const auto Extent = Measure->Measure(Value, Info);
    const float Left = FMath::RoundToFloat(X - (Center ? Extent.X * .5f : 0));
    const float Top = FMath::RoundToFloat(BaselineY - Extent.Y - Measure->GetBaseline(Info));
    auto Draw = [&](float Offset, FLinearColor Tint) {
        FSlateDrawElement::MakeText(
            *Out, NextLayer(),
            Canvas.ToPaintGeometry(FVector2f(Extent.X + 4, Extent.Y + 2),
                                   FSlateLayoutTransform(FVector2f(Left, Top + Offset))),
            Value, Info, ESlateDrawEffect::None, Tint);
    };
    if (Shadow)
        Draw(1, FLinearColor(0, 0, 0, .6f));
    Draw(0, Color);
}
