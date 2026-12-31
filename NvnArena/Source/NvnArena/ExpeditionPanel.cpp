#include "Expedition.h"
#include "NvnDraftPage.h"
#include "GameFramework/PlayerController.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "Widgets/SOverlay.h"
#include "Rendering/DrawElements.h"
#include "Styling/CoreStyle.h"
#include "Fonts/FontMeasure.h"
#include "Framework/Application/SlateApplication.h"

namespace {
// All HUD rectangles use the same 1440-wide canvas for painting and hit testing.
FBox2D CardBounds(int Index, double Bottom) {
    const FVector2D P(720 - 2 * 194 + 3 + Index * 194, Bottom - 114);
    return FBox2D(P, P + FVector2D(188, 96));
}
const FBox2D GuideButton({1246, 20}, {1418, 64});
const FBox2D GuidePanel({1126, 70}, {1418, 496});
const FBox2D TimePanel({531, 18}, {909, 72});
const FBox2D LocationPanel({20, 18}, {320, 94});

class SExpeditionPanel : public SLeafWidget {
  public:
    SLATE_BEGIN_ARGS(SExpeditionPanel) {}
    SLATE_ARGUMENT(FExpedition *, Mode)
    SLATE_END_ARGS()
    void Construct(const FArguments &Args) { Mode = Args._Mode; }
    bool SupportsKeyboardFocus() const override { return true; }
    FVector2D ComputeDesiredSize(float) const override { return {1440, 810}; }

    FReply OnKeyDown(const FGeometry &, const FKeyEvent &Event) override {
        auto &M = *Mode;
        const auto Key = Event.GetKey();
        if (Key == EKeys::H && !Event.IsRepeat())
            ShowGuide = !ShowGuide;
        if (!Event.IsRepeat()) {
            if (Key == EKeys::SpaceBar)
                M.TogglePause();
            if (Key == EKeys::F5)
                M.SaveWorld();
            if (Key == EKeys::F6)
                M.CycleSlot();
            if (Key == EKeys::F9) {
                Drag = Pan = false;
                M.LoadWorld();
                return FReply::Handled().ReleaseMouseCapture();
            }
        }
        if (Key == EKeys::Home || Key == EKeys::F)
            M.Follow = true;
        if (Key == EKeys::Tab && M.Party.Num() == 4)
            M.Selection = {0, 1, 2, 3};
        if (Key == EKeys::X)
            for (int I : M.Selection)
                M.Party[I].Stop();
        if (Key == EKeys::Q || Key == EKeys::E)
            M.Yaw += Key == EKeys::Q ? -10 : 10;
        const FKey Keys[] = {EKeys::F1, EKeys::F2, EKeys::F3, EKeys::F4};
        for (int I = 0; I < 4; ++I)
            if (Key == Keys[I] && !Event.IsRepeat()) {
                M.Select(I, Event.IsShiftDown());
                M.Follow = true;
            }
        return FReply::Handled();
    }
    FReply OnMouseWheel(const FGeometry &, const FPointerEvent &E) override {
        Mode->Zoom = FMath::Clamp(Mode->Zoom - E.GetWheelDelta() * 160., 720., 3800.);
        return FReply::Handled();
    }
    FReply OnMouseButtonDown(const FGeometry &Geo, const FPointerEvent &E) override {
        auto &M = *Mode;
        const auto K = E.GetEffectingButton();
        Mouse = Start = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
        auto Handled = [&]() { return FReply::Handled().SetUserFocus(SharedThis(this)); };
        if (GuideButton.IsInside(Mouse)) {
            if (K == EKeys::LeftMouseButton)
                ShowGuide = !ShowGuide;
            return Handled();
        }
        if ((ShowGuide && GuidePanel.IsInside(Mouse)) || LocationPanel.IsInside(Mouse) || TimePanel.IsInside(Mouse))
            return Handled();
        for (int I = 0; I < M.Party.Num(); ++I) {
            if (!CardBounds(I, Bottom).IsInside(Mouse))
                continue;
            if (K == EKeys::LeftMouseButton) {
                M.Select(I, E.IsShiftDown());
                M.Follow = true;
            }
            return Handled();
        }
        if (K == EKeys::RightMouseButton) {
            M.Click(Mouse * Ratio);
        } else if (K == EKeys::MiddleMouseButton || K == EKeys::LeftMouseButton) {
            Pan = K == EKeys::MiddleMouseButton;
            Drag = !Pan;
            return Handled().CaptureMouse(SharedThis(this));
        }
        return Handled();
    }
    FReply OnMouseMove(const FGeometry &Geo, const FPointerEvent &E) override {
        auto P = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
        if (Pan)
            Mode->MoveCamera((P.Y - Mouse.Y) * Mode->Zoom / 1250., (Mouse.X - P.X) * Mode->Zoom / 1580.);
        Mouse = P;
        return FReply::Handled();
    }
    void OnMouseCaptureLost(const FCaptureLostEvent &) override { Pan = Drag = false; }
    FReply OnMouseButtonUp(const FGeometry &Geo, const FPointerEvent &E) override {
        auto &M = *Mode;
        if (Drag && E.GetEffectingButton() == EKeys::LeftMouseButton) {
            Mouse = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
            const bool Box = FVector2D::Distance(Start, Mouse) > 6;
            if (!E.IsShiftDown())
                M.Selection.Reset();
            int Best = -1;
            double Distance = 45;
            for (int I = 0; I < M.Party.Num(); ++I) {
                auto P = Screen(M.Party[I].Position + FVector(0, 0, 92));
                if (Box && FBox2D(Start.ComponentMin(Mouse), Start.ComponentMax(Mouse)).IsInside(P))
                    M.Selection.AddUnique(I);
                const double D = FVector2D::Distance(Mouse, P);
                if (D < Distance) {
                    Best = I;
                    Distance = D;
                }
            }
            if (!Box && Best >= 0)
                M.Select(Best, E.IsShiftDown());
        }
        Pan = Drag = false;
        return FReply::Handled().ReleaseMouseCapture();
    }

    int32 OnPaint(const FPaintArgs &, const FGeometry &Geo, const FSlateRect &, FSlateWindowElementList &Out,
                  int32 Layer, const FWidgetStyle &, bool) const override {
        auto &M = *Mode;
        int W, H;
        M.Game.PC->GetViewportSize(W, H);
        if (W <= 0 || Geo.GetLocalSize().X <= 0)
            return Layer;
        Ratio = W / 1440.;
        Scale = Geo.GetLocalSize().X / 1440.;
        Bottom = Geo.GetLocalSize().Y / Scale;
        auto Canvas = Geo.MakeChild(FVector2f(1440, Bottom), FSlateLayoutTransform(float(Scale)));
        using Color = FLinearColor;
        const Color Paper(1.f, .91f, .73f), Gold(1.f, .68f, .29f), Ice(.38f, .91f, .96f),
            Muted(.70f, .59f, .44f), Brass(.53f, .30f, .12f), Ink(.012f, .009f, .007f, .96f);
        auto Rect = [&](float X, float Y, float Width, float Height, Color C, const FSlateBrush *Art = nullptr) {
            FSlateDrawElement::MakeBox(
                Out, ++Layer,
                Canvas.ToPaintGeometry(FVector2f(Width, Height), FSlateLayoutTransform(FVector2f(X, Y))),
                Art ? Art : FCoreStyle::Get().GetBrush("WhiteBrush"), ESlateDrawEffect::None, C);
        };
        auto Art = [&](const TCHAR *Key, float X, float Y, float Width, float Height, Color Tint = Color::White) {
            if (auto *Brush = M.Game.Page->IconFor(Key))
                Rect(X, Y, Width, Height, Tint, Brush);
        };
        auto Panel = [&](const FBox2D &R, float Light) {
            const float X = R.Min.X, Y = R.Min.Y, Width = R.GetSize().X, Height = R.GetSize().Y;
            if (auto *Source = M.Game.Page->IconFor(TEXT("cache:summary_pane"))) {
                // Preserve the scrollwork at the corners even on the short party cards.
                FSlateBrush Frame = *Source;
                Frame.DrawAs = ESlateBrushDrawType::Box;
                Frame.Margin = FMargin(.30f, .29f, .30f, .08f);
                // Slate sizes the nine-slice margins from the source texture in pixels.
                const float Shrink = FMath::Min(.22f, Height / 330.f);
                auto Geometry = Canvas.ToPaintGeometry(FVector2f(Width, Height) / Shrink,
                    FSlateLayoutTransform(FVector2f(X, Y)), FSlateRenderTransform(Shrink), FVector2f(0, 0));
                FSlateDrawElement::MakeBox(Out, ++Layer, Geometry, &Frame, ESlateDrawEffect::None,
                                           Color(Light, Light, Light, .98f));
            } else {
                Rect(X, Y, Width, Height, Brass);
                Rect(X + 2, Y + 2, Width - 4, Height - 4, Ink);
            }
        };
        auto Measure = FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
        auto Text = [&](float X, float Y, const FString &Value, int Size, Color C, bool Key = false) {
            const auto Font = Key ? M.Game.Page->FontFor(Size, true) : M.Game.Page->SongFont(Size);
            const auto Extent = Measure->Measure(Value, Font);
            const FVector2f Origin(FMath::RoundToFloat(X - Extent.X * .5f), FMath::RoundToFloat(Y - Extent.Y * .5f));
            FSlateDrawElement::MakeText(
                Out, ++Layer,
                Canvas.ToPaintGeometry(FVector2f(Extent.X + 4, Extent.Y + 2), FSlateLayoutTransform(Origin)), Value,
                Font, ESlateDrawEffect::None, C);
        };
        auto Ring = [&](FVector Center, double Radius, Color C) {
            TArray<FVector2f> P;
            for (int J = 0; J <= 32; ++J) {
                double A = J * UE_DOUBLE_PI / 16;
                P.Add(FVector2f(Screen(Center + FVector(cos(A) * Radius, sin(A) * Radius, 5))));
            }
            FSlateDrawElement::MakeLines(Out, ++Layer, Canvas.ToPaintGeometry(), P, ESlateDrawEffect::None, C,
                                         true, 2);
        };
        if (Drag) {
            auto A = Start.ComponentMin(Mouse), B = Start.ComponentMax(Mouse);
            Rect(A.X, A.Y, B.X - A.X, B.Y - A.Y, Color(.15f, .77f, .83f, .16f));
            Rect(A.X, A.Y, B.X - A.X, 1, Ice);
            Rect(A.X, B.Y, B.X - A.X, 1, Ice);
            Rect(A.X, A.Y, 1, B.Y - A.Y, Ice);
            Rect(B.X, A.Y, 1, B.Y - A.Y, Ice);
        }
        for (int I = 0; I < M.Party.Num(); ++I) {
            const auto &Unit = M.Party[I];
            const bool Selected = M.Selection.Contains(I);
            const auto &Info = M.Game.Rules.Data().Characters[Unit.Card.Face];
            if (Selected) {
                Ring(Unit.Position, 46, Ice);
                if (Unit.Moving())
                    Ring(Unit.Path.Last(), 28, Gold);
            }
            const auto Bounds = CardBounds(I, Bottom);
            const float X = Bounds.Min.X, Y = Bounds.Min.Y;
            const bool Hot = Bounds.IsInside(Mouse);
            Panel(Bounds, Selected ? 2.1f : (Hot ? 1.45f : .85f));
            if (Selected || Hot)
                Art(TEXT("cache:btn_next_d"), X + 72, Y + 16, 104, 31,
                    Selected ? Color::White : Color(.60f, .60f, .60f));
            const auto Portrait = FString::Printf(TEXT("portrait:%d"), Unit.Card.Face);
            Art(*Portrait, X + 15, Y + 11, 53, 72, Selected ? Color::White : Color(.64f, .64f, .64f));
            Art(Selected ? TEXT("cache:portrait_frame_active") : TEXT("cache:portrait_frame_inactive"),
                X + 11, Y + 6, 61, 82, Selected ? Gold : Color::White);
            Art(TEXT("cache:btn_hb_unselected"), X + 24, Y + 68, 35, 20);
            Text(X + 41, Y + 78, FString::Printf(TEXT("F%d"), I + 1), 13, Paper, true);
            Text(X + 124, Y + 31, Info.CareerName, 20, Selected ? Paper : Muted);
            Art(TEXT("cache:divider_levelup"), X + 79, Y + 49, 90, 8, Color(2, 2, 2));
            Text(X + 124, Y + 68, FString::Printf(TEXT("%d级·%s"), Unit.Card.Level,
                 Unit.Moving() ? TEXT("行军") : TEXT("待命")), 16, Unit.Moving() ? Ice : (Selected ? Gold : Muted));
        }

        Panel(LocationPanel, 1.65f);
        Panel(TimePanel, 1.65f);
        Text(624, 45, M.TimeLabel(), 18, Paper);
        Rect(711, 31, 1, 28, Brass);
        Text(806, 45, FString::Printf(TEXT("档位 %d  %s"), M.Slot, *M.SlotStatus), 16, Gold);
        Art(TEXT("cache:ico_origin"), 39, 33, 46, 46);
        Text(138, 42, TEXT("北境远征"), 16, Gold);
        Text(138, 68, TEXT("登 陆 滩"), 22, Paper);
        Rect(196, 38, 1, 36, Brass);
        Text(251, 56,
             M.Party.IsEmpty()        ? TEXT("登陆中")
             : M.Paused || M.Inactive ? TEXT("已暂停")
             : M.Follow               ? TEXT("镜头跟随")
                                      : TEXT("自由镜头"),
             17, M.Paused || M.Inactive ? Gold : Paper);
        if (M.MessageTime > 0) {
            Panel(FBox2D({20, 97}, {386, 149}), 1.25f);
            Text(203, 123, M.Message, 17, Gold);
        }

        const bool Highlight = ShowGuide || GuideButton.IsInside(Mouse);
        Art(Highlight ? TEXT("cache:btn_next_h") : TEXT("cache:btn_next_d"),
            GuideButton.Min.X, GuideButton.Min.Y, GuideButton.GetSize().X, GuideButton.GetSize().Y);
        Text(1312, 42, ShowGuide ? TEXT("收起指引") : TEXT("操作指引"), 18, Paper);
        Art(TEXT("cache:btn_hb_unselected"), 1362, 29, 31, 26);
        Text(1377, 42, TEXT("H"), 15, Gold, true);
        if (ShowGuide) {
            Panel(GuidePanel, 1.7f);
            static const TCHAR *const Hints[][2] = {
                {TEXT("左键点选或框选"), TEXT("选择队员")}, {TEXT("Shift + 左键"), TEXT("加选队员")},
                {TEXT("F1 - F4"), TEXT("单选队员")}, {TEXT("Tab"), TEXT("选择全队")},
                {TEXT("右键"), TEXT("移动或改令")}, {TEXT("X"), TEXT("停止移动")},
                {TEXT("空格"), TEXT("暂停或继续")}, {TEXT("中键拖动"), TEXT("平移镜头")},
                {TEXT("滚轮"), TEXT("缩放镜头")}, {TEXT("Q / E"), TEXT("旋转镜头")},
                {TEXT("F"), TEXT("跟随队员")}, {TEXT("F5"), TEXT("保存远征")},
                {TEXT("F6"), TEXT("切换档位")}, {TEXT("F9"), TEXT("读取远征")}};
            for (int I = 0; I < UE_ARRAY_COUNT(Hints); ++I) {
                const float Y = GuidePanel.Min.Y + 31 + 28 * I;
                Text(1208, Y, Hints[I][0], 16, Gold);
                Text(1339, Y, Hints[I][1], 16, Paper);
            }
        }
        return Layer;
    }

  private:
    FVector2D Screen(FVector P) const {
        FVector2D Pixel;
        if (!Mode->Game.PC->ProjectWorldLocationToScreen(P, Pixel))
            return {-5000, -5000};
        return Pixel / Ratio;
    }
    FExpedition *Mode = nullptr;
    FVector2D Mouse{}, Start{};
    bool Drag = false, Pan = false, ShowGuide = false;
    mutable double Scale = 1, Ratio = 1, Bottom = 810;
};
} // namespace

void FExpedition::InstallPanel() {
    Game.Overlay = SNew(SOverlay) + SOverlay::Slot()[SNew(SExpeditionPanel).Mode(this)];
    GEngine->GameViewport->AddViewportWidgetContent(Game.Overlay.ToSharedRef(), 21);
}

bool FExpedition::CheckControls(FVector2D GoalPixel) {
    auto Panel = Game.Overlay->GetChildren()->GetChildAt(0);
    const auto &Geo = Panel->GetCachedGeometry();
    const auto Size = Geo.GetLocalSize();
    int Width, Height;
    Game.PC->GetViewportSize(Width, Height);
    if (!Width || !Height || Size.X <= 0)
        return false;
    auto Key = [&](const FKey &K) {
        Panel->OnKeyDown(Geo, FKeyEvent(K, FModifierKeysState(), 0, false, 0, 0));
    };
    auto Mouse = [&](FKey Button, FVector2D Start, FVector2D End) {
        const auto A = Geo.LocalToAbsolute(Start), B = Geo.LocalToAbsolute(End);
        TSet<FKey> Held{Button};
        Panel->OnMouseButtonDown(Geo, FPointerEvent(0, A, A, Held, Button, 0, FModifierKeysState()));
        Panel->OnMouseButtonUp(Geo, FPointerEvent(0, B, A, Held, Button, 0, FModifierKeysState()));
    };
    Key(EKeys::SpaceBar);
    Key(EKeys::F3);
    if (!Paused || Selection.Num() != 1 || Selection[0] != 2)
        return false;
    const double CanvasScale = Size.X / 1440.;
    for (int I = 0; I < 4; ++I) {
        auto Portrait = (CardBounds(I, Size.Y / CanvasScale).Min + FVector2D(40, 40)) * CanvasScale;
        Mouse(EKeys::LeftMouseButton, Portrait, Portrait);
        if (Selection.Num() != 1 || Selection[0] != I)
            return false;
    }
    auto Button = GuideButton.GetCenter() * CanvasScale;
    Mouse(EKeys::LeftMouseButton, Button, Button);
    auto Guide = GuidePanel.GetCenter() * CanvasScale;
    Mouse(EKeys::LeftMouseButton, Guide, Guide);
    Mouse(EKeys::RightMouseButton, Guide, Guide);
    if (Selection.Num() != 1 || Selection[0] != 3 || MessageTime > 0)
        return false;
    Key(EKeys::H);
    Mouse(EKeys::LeftMouseButton, Guide, Guide);
    if (!Selection.IsEmpty())
        return false;
    Mouse(EKeys::LeftMouseButton, Size * .15f, Size * .85f);
    if (Selection.Num() != 4)
        return false;
    Key(EKeys::Tab);
    auto ClickAt = GoalPixel * FVector2D(Size.X / Width, Size.Y / Height);
    Mouse(EKeys::RightMouseButton, ClickAt, ClickAt);
    return !Party.ContainsByPredicate([](const FWalker &W) { return !W.Moving(); });
}
