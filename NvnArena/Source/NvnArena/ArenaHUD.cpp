#include "Arena.h"
#include "NvnDraftPage.h"
#include "Engine/Engine.h"
#include "Engine/GameViewportClient.h"
#include "GameFramework/PlayerController.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Input/SEditableTextBox.h"
#include "Framework/Application/SlateApplication.h"
#include "Rendering/DrawElements.h"
#include "Fonts/FontMeasure.h"
#include "Styling/CoreStyle.h"
#include "Brushes/SlateRoundedBoxBrush.h"

namespace {
using V = FVector2D;
using C = FLinearColor;
C Hue(const TCHAR *Hex) { return C::FromSRGBColor(FColor::FromHex(Hex)); }
const C Gold = Hue(TEXT("e9c37d")), Ice = Hue(TEXT("7fd0ef")), Red = Hue(TEXT("ee9580")),
        Ink = Hue(TEXT("080609ef")), Paper = Hue(TEXT("f3ead8")), Dim = Hue(TEXT("b9ad96")),
        Rim = Hue(TEXT("876c45")), High = Hue(TEXT("ffe5aa"));
const FKey Members[] = {EKeys::F1, EKeys::F2, EKeys::F3, EKeys::F4, EKeys::F5, EKeys::F6, EKeys::F7, EKeys::F8};
enum EHudControl {
    ChatButton = 5,
    AdvanceButton,
    StopButton,
    HoldButton,
    CancelButton,
    BookButton,
    Blocked = 99
};
const FKey Keys[] = {EKeys::Q, EKeys::W, EKeys::E, EKeys::R};
const FKey Digits[] = {EKeys::Zero, EKeys::One, EKeys::Two,   EKeys::Three, EKeys::Four,
                       EKeys::Five, EKeys::Six, EKeys::Seven, EKeys::Eight, EKeys::Nine};
struct FButtonArea {
    FBox2D Box;
    int Id;
};
} // namespace
class SArenaHUD : public SLeafWidget {
  public:
    SLATE_BEGIN_ARGS(SArenaHUD) {}
    SLATE_ARGUMENT(FArena *, Game) SLATE_END_ARGS() void Construct(const FArguments &Args) {
        Game = Args._Game;
    }
    bool SupportsKeyboardFocus() const override { return true; }
    V ComputeDesiredSize(float) const override { return {1440, 810}; }
    FArena *Game = nullptr;
    mutable TArray<FButtonArea> Buttons;
    mutable float Scale = 1, Ratio = 1;
    bool Drag = false, Pan = false;
    V Mouse = V::ZeroVector, Start = V::ZeroVector;
    V Screen(nvn::Vec P, float Z = 0) const {
        V Out(0, 0);
        Game->PC->ProjectWorldLocationToScreen(FArena::Point(P, Z), Out);
        return Out / Ratio;
    }
    nvn::Vec Ground(V At) const {
        FVector O, D;
        if (!Game->PC->DeprojectScreenPositionToWorld(At.X * Ratio, At.Y * Ratio, O, D) ||
            FMath::IsNearlyZero(D.Z))
            return {};
        auto P = O - D * (O.Z / D.Z);
        return {float(P.Y), float(P.X)};
    }
    int Pick() const {
        double Best = 1;
        int Hit = -1;
        for (auto &F : Game->State().units) {
            if (!F.hp || (F.side && F.hidden()))
                continue;
            auto D = Screen(F.pos, 92) - Mouse;
            auto R = FMath::Max(25., 48. * 1440 / Game->Width);
            double Score = (D.X * D.X + D.Y * D.Y * .36) / (R * R);
            if (Score < Best) {
                Best = Score;
                Hit = F.id;
            }
        }
        return Hit;
    }
    int Button() const {
        for (int I = Buttons.Num() - 1; I >= 0; --I)
            if (Buttons[I].Box.IsInside(Mouse))
                return Buttons[I].Id;
        return -1;
    }
    void Pause() {
        if (Game->State().winner < 0) {
            Game->Sim.pause(!Game->State().paused);
            Game->Message.Empty();
        }
    }
    void Press(int Id, bool Add) {
        auto &G = *Game;
        if (Id == 0) {
            Drag = Pan = false;
            G.Return();
        } else if (Id == 1)
            Pause();
        else if (Id == 2)
            G.ShowLog = !G.ShowLog;
        else if (Id == 3) {
            G.Sim.newRound();
            G.ResetRound();
        } else if (Id == 4) {
            G.Sim.autoBlue = !G.Sim.autoBlue;
        } else if (Id == ChatButton)
            G.ToggleChat(true);
        else if (Id == AdvanceButton) {
            G.Aim = -2;
            G.Book = -1;
            G.Notify(TEXT("选择攻击目标或地点"));
        } else if (Id == StopButton)
            G.Issue({"stop"});
        else if (Id == HoldButton)
            G.Issue({"hold"});
        else if (Id == CancelButton) {
            G.Aim = G.Book = G.Inspect = -1;
            G.Message.Empty();
            G.ShowLog = false;
        } else if (Id == BookButton) {
            G.Book = G.Book == -1 ? -2 : -1;
            G.Aim = -1;
            G.Message.Empty();
        } else if (Id == Blocked)
            return;
        else if (Id >= 100)
            G.Skill(Id - 100);
        else if (Id >= 10)
            G.Select(Id - 10, Add);
    }
    FReply OnKeyDown(const FGeometry &, const FKeyEvent &E) override {
        if (E.IsRepeat())
            return FReply::Handled();
        auto &G = *Game;
        const auto &S = G.State();
        auto K = E.GetKey();
        for (int I = 0; I < S.size; I++)
            if (K == Members[I]) {
                G.Select(I, E.IsShiftDown());
                return FReply::Handled();
            }
        if (K == EKeys::B) {
            Press(0, false);
            return FReply::Handled();
        }
        if (K == EKeys::Escape) {
            G.Aim = G.Book = G.Inspect = -1;
            G.ShowLog = false;
            G.Message.Empty();
        } else if (K == EKeys::SpaceBar)
            Pause();
        else if (K == EKeys::Enter)
            G.ToggleChat(true);
        else if (K == EKeys::L)
            Press(2, false);
        else if (K == EKeys::Home) {
            G.Pan = V::ZeroVector;
            G.Width = S.size >= 5 ? 2200 : 1900;
        } else if (K == EKeys::Tab) {
            for (int I = 1; I <= S.size; ++I) {
                int Next = (G.Owner() + I) % S.size;
                if (S.units[Next].hp) {
                    G.Select(Next);
                    break;
                }
            }
        } else if (K == EKeys::S)
            G.Issue({"stop"});
        else if (K == EKeys::H)
            G.Issue({"hold"});
        else if (K == EKeys::A) {
            Press(AdvanceButton, false);
        } else if (K == EKeys::F && G.Owner() >= 0 && S.units[G.Owner()].role == nvn::Mage) {
            Press(BookButton, false);
        } else {
            for (int I = 0; I < 10; I++)
                if (K == Digits[I]) {
                    if (E.IsControlDown())
                        G.Groups.Add(I, G.Selected);
                    else if (auto *Group = G.Groups.Find(I)) {
                        G.Selected.clear();
                        for (int Id : *Group)
                            if (S.units[Id].hp)
                                G.Selected.push_back(Id);
                        G.Aim = G.Book = -1;
                    }
                }
            if (G.Owner() >= 0)
                for (int I = 0; I < 4; I++)
                    if (K == Keys[I]) {
                        auto &F = S.units[G.Owner()];
                        if (G.Book == -2) {
                            G.Book = I;
                            G.Notify(TEXT("法术书   ·   选择已准备的法术"));
                            break;
                        }
                        int Skill = G.Book >= 0 ? nvn::Book[G.Book][I] : nvn::Paths[F.branch][I];
                        if (nvn::contains(F.skills, Skill))
                            G.Skill(Skill);
                        else
                            G.Notify(TEXT("尚未准备该技能"));
                    }
        }
        return FReply::Handled();
    }
    FReply OnMouseWheel(const FGeometry &, const FPointerEvent &E) override {
        Game->Width = FMath::Clamp(Game->Width - E.GetWheelDelta() * 150, 850.f, 2950.f);
        return FReply::Handled();
    }
    FReply OnMouseMove(const FGeometry &Geo, const FPointerEvent &E) override {
        V Next = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
        if (Pan) {
            auto P = Ground(Mouse) - Ground(Next);
            Game->Pan = (Game->Pan + V(P.x, P.y)).GetClampedToMaxSize(850);
        }
        Mouse = Next;
        return FReply::Handled();
    }
    FReply OnMouseButtonDown(const FGeometry &Geo, const FPointerEvent &E) override {
        auto &G = *Game;
        Mouse = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
        auto K = E.GetEffectingButton();
        int Id = Pick(), Btn = Button();
        auto P = Ground(Mouse).limit();
        if (K == EKeys::LeftMouseButton && Btn >= 10 && Btn < 18 && G.Aim >= 0 &&
            nvn::spell(G.Aim).aim == nvn::Friend) {
            G.Issue({"cast", G.State().units[Btn - 10].pos, Btn - 10, G.Aim});
            return FReply::Handled();
        }
        if (K == EKeys::LeftMouseButton && Btn >= 0) {
            Press(Btn, E.IsShiftDown());
            return FReply::Handled();
        }
        if (K == EKeys::RightMouseButton) {
            if (G.Aim != -1 || G.Book != -1) {
                G.Aim = G.Book = -1;
                G.Message.Empty();
            } else if (Btn < 0) {
                if (Id < 0)
                    G.Issue({"move", P});
                else
                    G.Issue({G.State().units[Id].side ? "attack" : "follow", G.State().units[Id].pos, Id});
            }
        } else if (K == EKeys::LeftMouseButton) {
            if (G.Aim == -2) {
                if (Id >= 0 && G.State().units[Id].side)
                    G.Issue({"attack", G.State().units[Id].pos, Id});
                else
                    G.Issue({"advance", P});
            } else if (G.Aim >= 0) {
                if (nvn::spell(G.Aim).aim == nvn::Ground)
                    G.Issue({"cast", P, -1, G.Aim});
                else if (Id >= 0)
                    G.Issue({"cast", G.State().units[Id].pos, Id, G.Aim});
                else
                    G.Notify(TEXT("请选择角色"));
            } else {
                Drag = true;
                Start = Mouse;
            }
        } else if (K == EKeys::MiddleMouseButton)
            Pan = true;
        auto R = FReply::Handled().SetUserFocus(SharedThis(this));
        if (Pan || Drag)
            R.CaptureMouse(SharedThis(this));
        return R;
    }
    void OnMouseCaptureLost(const FCaptureLostEvent &) override { Drag = Pan = false; }
    FReply OnMouseButtonUp(const FGeometry &Geo, const FPointerEvent &E) override {
        Mouse = Geo.AbsoluteToLocal(E.GetScreenSpacePosition()) / Scale;
        if (Drag && E.GetEffectingButton() == EKeys::LeftMouseButton) {
            Drag = false;
            bool Add = E.IsShiftDown();
            if ((Start - Mouse).Size() < 6)
                Game->Select(Pick(), Add);
            else {
                FBox2D Box(ForceInit);
                Box += Start;
                Box += Mouse;
                if (!Add)
                    Game->Select(-1);
                for (auto &F : Game->State().units)
                    if (!F.side && F.hp && Box.IsInside(Screen(F.pos, 80)) &&
                        !nvn::contains(Game->Selected, F.id))
                        Game->Select(F.id, true);
            }
        }
        if (E.GetEffectingButton() == EKeys::MiddleMouseButton)
            Pan = false;
        return FReply::Handled().ReleaseMouseCapture();
    }
    void DrawConsole(const FGeometry &Canvas, FSlateWindowElementList &Out, int32 &Layer, float Y) const;
    int32 OnPaint(const FPaintArgs &, const FGeometry &Geo, const FSlateRect &, FSlateWindowElementList &Out,
                  int32 Layer, const FWidgetStyle &, bool) const override;
};

int32 SArenaHUD::OnPaint(const FPaintArgs &, const FGeometry &Geo, const FSlateRect &,
                         FSlateWindowElementList &Out, int32 Layer, const FWidgetStyle &, bool) const {
    auto &G = *Game;
    auto &S = G.State();
    if (!G.Playing)
        return Layer;
    Buttons.Reset();
    int W, H;
    G.PC->GetViewportSize(W, H);
    if (W <= 0 || Geo.GetLocalSize().X <= 0)
        return Layer;
    Scale = Geo.GetLocalSize().X / 1440.f;
    Ratio = W / 1440.f;
    float Y = Geo.GetLocalSize().Y / Scale;
    auto Canvas = Geo.MakeChild(FVector2f(1440, Y), FSlateLayoutTransform(Scale));
    auto Rect = [&](float X, float T, float L, float B, C Color, const FSlateBrush *Brush = nullptr) {
        if (L <= 0 || B <= 0)
            return;
        FSlateDrawElement::MakeBox(
            Out, ++Layer, Canvas.ToPaintGeometry(FVector2f(L, B), FSlateLayoutTransform(FVector2f(X, T))),
            Brush ? Brush : FCoreStyle::Get().GetBrush("WhiteBrush"), ESlateDrawEffect::None, Color);
    };
    auto Text = [&](float X, float T, const FString &Value, int Size, C Color, bool Center = false) {
        auto Font = G.Page->FontFor(Size, true, 1);
        if (Center)
            X -= FSlateApplication::Get().GetRenderer()->GetFontMeasureService()->Measure(Value, Font).X * .5;
        FSlateDrawElement::MakeText(
            Out, ++Layer, Canvas.ToPaintGeometry(FVector2f(1440, 60), FSlateLayoutTransform(FVector2f(X, T))),
            Value.Replace(TEXT("−"), TEXT("-")), Font, ESlateDrawEffect::None, Color);
    };
    auto Line = [&](TArray<FVector2f> P, C Color, float Thickness = 1.6f) {
        FSlateDrawElement::MakeLines(Out, ++Layer, Canvas.ToPaintGeometry(), P, ESlateDrawEffect::None, Color,
                                     true, Thickness);
    };
    auto Ring = [&](nvn::Vec P, float R, C Color) {
        TArray<FVector2f> Points;
        for (int I = 0; I <= 64; I++)
            Points.Add(FVector2f(Screen(P + nvn::Vec{R, 0}.rotate(2 * nvn::Pi * I / 64))));
        Line(MoveTemp(Points), Color, 2);
    };
    int Hover = Pick();
    TArray<V> Labels;
    for (const auto &Z : S.zones)
        Ring(Z.pos, nvn::spell(Z.kind).area, C(1, .6f, .1f, .64f));
    if (G.Aim != -1 && G.Owner() >= 0) {
        if (G.Aim >= 0 && nvn::spell(G.Aim).range > 0)
            Ring(S.units[G.Owner()].pos, nvn::spell(G.Aim).range, C(.3f, .92f, 1, .6f));
        Ring(Ground(Mouse).limit(), G.Aim == -2 ? 36 : FMath::Max(25, nvn::spell(G.Aim).area), Gold);
    }
    for (auto &F : S.units) {
        if (!F.hp || (F.hidden() && F.side))
            continue;
        C Tint = F.side ? Red : Ice;
        bool Sel = nvn::contains(G.Selected, F.id);
        // Leave breaks at the cardinal points, with a longer tick for the selected unit.
        const bool Accent = Sel || Hover == F.id || G.Inspect == F.id;
        const float Radius = Accent ? 54.f : 41.f;
        for (int Quadrant = 0; Quadrant < 4; Quadrant++) {
            const double A = nvn::Pi * .5 * Quadrant;
            auto Direction = nvn::Vec{1, 0}.rotate(A);
            TArray<FVector2f> Arc;
            for (int J = 1; J < 16; J++)
                Arc.Add(FVector2f(Screen(F.pos + Direction.rotate(J * nvn::Pi / 32) * Radius)));
            Line(MoveTemp(Arc), Accent ? High : Tint, Accent ? 2.6f : 2.f);
            if (Accent)
                Line({FVector2f(Screen(F.pos + Direction * (Radius - 5))),
                      FVector2f(Screen(F.pos + Direction * (Radius + 8)))},
                     High, 2.6f);
        }
        if (Sel && (F.order.action == "move" || F.order.action == "advance")) {
            Ring(F.order.pos, 16, Ice);
            Line({FVector2f(Screen(F.pos)), FVector2f(Screen(F.order.pos))}, C(.3f, .8f, 1, .5f));
        }
        auto Pt = Screen(F.pos, 215);
        for (int I = 0; I < Labels.Num(); I++) {
            if (FMath::Abs(Pt.X - Labels[I].X) < 92 && FMath::Abs(Pt.Y - Labels[I].Y) < 38) {
                Pt.Y = Labels[I].Y - 39;
                I = -1;
            }
        }
        Labels.Add(Pt);
        const bool Detail = Sel || Hover == F.id || G.Inspect == F.id;
        float Width = Detail ? 106 : 72;
        float X = Pt.X - Width / 2;
        Rect(X - 2, Pt.Y - 2, Width + 4, 10, Detail ? Gold : Ink);
        Rect(X - 1, Pt.Y - 1, Width + 2, 8, Ink);
        Rect(X, Pt.Y, Width * F.hp / F.maxHp, 6, Tint);
        Rect(X, Pt.Y, Width * F.hp / F.maxHp, 2, C(1, 1, 1, .25f));
        for (int Tick = 1; Tick < 4; Tick++)
            Rect(X + Width * Tick / 4, Pt.Y, 1, 6, C(0, 0, 0, .5f));
        if (Detail)
            for (float Edge : {X - 6, X + Width + 6})
                Line({{Edge - 3, float(Pt.Y + 3)},
                      {Edge, float(Pt.Y)},
                      {Edge + 3, float(Pt.Y + 3)},
                      {Edge, float(Pt.Y + 6)},
                      {Edge - 3, float(Pt.Y + 3)}},
                     High);
        auto Label = FString::Printf(TEXT("%d %s"), F.id % S.size + 1,
                                     *G.Rules.Data().Characters[F.card.face].CareerName);
        if (Detail)
            Label += FString::Printf(TEXT("  %d/%d"), F.hp, F.maxHp);
        Text(Pt.X, Pt.Y - (Detail ? 25 : 22), Label, Detail ? 15 : 13, Detail ? High : Paper, true);
        if (F.preparing >= 0)
            Text(Pt.X, Pt.Y + 10, G.Caption(F.preparing), 12, Gold, true);
        else if (F.stun > 0 || F.has(nvn::Net) || F.has(nvn::Sleep) || F.hidden())
            Text(Pt.X, Pt.Y + 10,
                 F.stun > 0        ? TEXT("眩晕")
                 : F.has(nvn::Net) ? TEXT("束缚")
                 : F.hidden()      ? TEXT("隐身")
                                   : TEXT("睡眠"),
                 12, Gold, true);
    }
    for (auto &M : S.shots)
        if (M.delay <= nvn::Eps && S.winner == -1) {
            auto D = (S.units[M.to].pos - M.pos).norm();
            auto P = Screen(M.pos, 92);
            C Color = M.skill == nvn::Magic ? C(.62f, .39f, 1) : Gold;
            for (int I = 0; I < 6; I++) {
                Color.A = .94f - I * .15f;
                Line({FVector2f(Screen(M.pos - D * (I + 1) * 8, 92)), FVector2f(Screen(M.pos - D * I * 8, 92))},
                     Color, 5.f - I * .7f);
            }
            Line({FVector2f(P.X - 2, P.Y), FVector2f(P.X + 2, P.Y)}, Paper, 5);
        }
    TMap<int, int> Stacks;
    for (auto &N : G.Numbers) {
        auto P = Screen(S.units[N.Unit].pos, 225);
        float Age = S.elapsed + G.Outro - N.Birth;
        Text(P.X + 54 + Age * 35, P.Y - 36 - 56 * Age + 28 * Stacks.FindOrAdd(N.Unit)++, N.Value, 18,
             N.Heal ? Ice : Gold, true);
    }
    if (Drag) {
        FBox2D B(ForceInit);
        B += Start;
        B += Mouse;
        Rect(B.Min.X, B.Min.Y, B.GetSize().X, B.GetSize().Y, C(.16f, .78f, 1, .18f));
        Line({FVector2f(Start), FVector2f(Mouse.X, Start.Y), FVector2f(Mouse), FVector2f(Start.X, Mouse.Y),
              FVector2f(Start)},
             Ice);
    }
    DrawConsole(Canvas, Out, Layer, Y);
    return Layer;
}

void FArena::Chat(const FString &Text) {
    auto R = nvn::tacticsLine(Sim, TCHAR_TO_UTF8(*Text), Selected, HUD->Ground(HUD->Mouse));
    if (!R.ok()) {
        Notify(UTF8_TO_TCHAR(R.error.c_str()));
        return;
    }
    if (!R.ids.empty()) {
        Selected.clear();
        for (int Id : R.ids)
            if (Id >= 0 && Id < State().size && State().units[Id].hp)
                Selected.push_back(Id);
        Aim = Book = -1;
    }
    for (auto &KV : R.groups)
        Groups.Add(KV.first, KV.second);
    if (Round != State().round)
        ResetRound();
    Notify(R.lines.empty() ? FString(TEXT("指令已执行")) : FString(UTF8_TO_TCHAR(R.lines.front().c_str())));
}
void FArena::ToggleChat(bool Open) {
    Typing = Open;
    Input->SetVisibility(Open ? EVisibility::Visible : EVisibility::Collapsed);
    if (Open) {
        Input->SetText(FText::GetEmpty());
        FSlateApplication::Get().SetKeyboardFocus(Input);
    } else
        FocusArena(*this);
}
void FocusArena(FArena &G) {
    if (G.Playing)
        FSlateApplication::Get().SetKeyboardFocus(G.HUD);
    else
        FSlateApplication::Get().SetKeyboardFocus(G.Page);
}
void ShowArena(FArena &G, bool Show) {
    G.Overlay->SetVisibility(Show ? EVisibility::Visible : EVisibility::Collapsed);
    G.Page->SetVisibility(Show ? EVisibility::Collapsed : EVisibility::Visible);
    FocusArena(G);
}
void InstallHUD(FArena &G) {
    G.Overlay = SNew(SOverlay) + SOverlay::Slot()[SAssignNew(G.HUD, SArenaHUD).Game(&G)] +
                SOverlay::Slot()
                    .HAlign(HAlign_Center)
                    .VAlign(VAlign_Bottom)
                    .Padding(0, 0, 0,
                             170)[SAssignNew(G.Input, SEditableTextBox)
                                      .Visibility(EVisibility::Collapsed)
                                      .MinDesiredWidth(480)
                                      .HintText(FText::FromString(TEXT("输入战术命令   ·   help 查看帮助")))
                                      .OnTextCommitted_Lambda([&G](const FText &Value, ETextCommit::Type Type) {
                                          if (!G.Typing)
                                              return;
                                          if (Type == ETextCommit::OnEnter && !Value.IsEmpty())
                                              G.Chat(Value.ToString());
                                          G.ToggleChat(false);
                                      })];
    GEngine->GameViewport->AddViewportWidgetContent(G.Page.ToSharedRef(), 20);
    GEngine->GameViewport->AddViewportWidgetContent(G.Overlay.ToSharedRef(), 21);
    ShowArena(G, false);
}

// Run the duel through the same Slate hit testing and shortcut handlers used in play.
void TestInput(FArena &Game, int Stage) {
    auto &HUD = *Game.HUD;
    const auto &Geo = HUD.GetCachedGeometry();
    if (Stage == 2 || Stage == 3) {
        HUD.OnKeyDown(Geo,
                      FKeyEvent(Stage == 2 ? EKeys::SpaceBar : EKeys::W, FModifierKeysState(), 0, false, 0, 0));
        return;
    }
    V Mouse = Stage == 5 ? HUD.Screen({-480, 210}) : HUD.Screen(Game.State().units[1].pos, 92);
    if (Stage >= 6) {
        float Bottom = Geo.GetLocalSize().Y / HUD.Scale;
        // Roster, spell matrix, unprepared spell, then start/resume.
        const V Points[] = {{46, 213}, {1050, Bottom - 43}, {901, Bottom - 363}, {1171, Bottom - 73}};
        Mouse = Points[Stage - 6];
    }
    auto P = Geo.LocalToAbsolute(Mouse * HUD.Scale);
    FKey Key = Stage == 4 || Stage >= 6 ? EKeys::LeftMouseButton : EKeys::RightMouseButton;
    TSet<FKey> Held{Key};
    FPointerEvent Event(0, P, P, Held, Key, 0, FModifierKeysState());
    HUD.OnMouseButtonDown(Geo, Event);
    HUD.OnMouseButtonUp(Geo, Event);
}

void SArenaHUD::DrawConsole(const FGeometry &Canvas, FSlateWindowElementList &Out, int32 &Layer,
                            float Y) const {
    auto &G = *Game;
    auto &S = G.State();
    auto Measure = FSlateApplication::Get().GetRenderer()->GetFontMeasureService();
    auto Box = [&](float X, float T, float W, float H) {
        return Canvas.ToPaintGeometry(FVector2f(W, H), FSlateLayoutTransform(FVector2f(X, T)));
    };
    auto Rect = [&](float X, float T, float W, float H, C Color, const FSlateBrush *Brush = nullptr) {
        if (W > 0 && H > 0)
            FSlateDrawElement::MakeBox(Out, ++Layer, Box(X, T, W, H),
                                       Brush ? Brush : FCoreStyle::Get().GetBrush("WhiteBrush"),
                                       ESlateDrawEffect::None, Color);
    };
    auto Art = [&](const FString &Path, float X, float T, float W, float H, C Color = C::White) {
        if (auto *Brush = G.Page->IconFor(Path))
            Rect(X, T, W, H, Color, Brush);
    };
    auto Sprite = [&](const FString &Key, float X, float T, float W, float H, C Color = C::White) {
        Art(TEXT("cache:") + Key, X, T, W, H, Color);
    };
    auto Circle = [&](float X, float T, float Radius, C Color) {
        FSlateRoundedBoxBrush B(C::White, Radius);
        Rect(X - Radius, T - Radius, Radius * 2, Radius * 2, Color, &B);
    };
    auto Hit = [&](int Id, float X, float T, float W, float H) {
        FBox2D R(V(X, T), V(X + W, T + H));
        Buttons.Add({R, Id});
        return R.IsInside(Mouse);
    };
    auto Txt = [&](const FString &Label, float X, float Baseline, int Size, C Color, int Align = 0,
                   bool Bold = false, bool Shadow = false, float Limit = 0.f) {
        const auto Value = Label.Replace(TEXT("−"), TEXT("-"));
        auto Font = G.Page->FontFor(Size, Bold, Shadow ? 1 : 0);
        auto Extent = Measure->Measure(Value, Font);
        while (Limit > 0 && Extent.X > Limit && Size > 11) {
            Font = G.Page->FontFor(--Size, Bold, Shadow ? 1 : 0);
            Extent = Measure->Measure(Value, Font);
        }
        const float Left = FMath::RoundToFloat(X - Extent.X * Align * .5f);
        const float Top = FMath::RoundToFloat(Baseline - Extent.Y - Measure->GetBaseline(Font));
        FSlateDrawElement::MakeText(Out, ++Layer, Box(Left, Top, Extent.X + 4, Extent.Y + 2), Value, Font,
                                    ESlateDrawEffect::None, Color);
    };
    auto Frame = [&](float X, float T, float W, float H, C Color) {
        Rect(X, T, W, 1, Color);
        Rect(X, T + H - 1, W, 1, Color);
        Rect(X, T, 1, H, Color);
        Rect(X + W - 1, T, 1, H, Color);
    };
    auto Tab = [&](int Id, float X, float T, float W, const FString &Title, const FString &Key,
                   bool Active = false) {
        bool Hot = Hit(Id, X, T, W, 40);
        Sprite(Hot || Active ? TEXT("btn_normal_h") : TEXT("btn_normal_d"), X, T, W, 40, Hue(TEXT("c2a88f")));
        Txt(Title,
            X + W * .5f -
                (Key.Len() > 1   ? 22
                 : Key.IsEmpty() ? 0
                                 : 10),
            T + 26, 15, Hot ? High : Paper, 1);
        if (!Key.IsEmpty())
            Txt(Key, X + W - 18, T + 26, 14, Gold, 2);
    };
    auto Orb = [&](float X, float T, C Color, float Amount) {
        Circle(X, T, 50, Hue(TEXT("130e0b")));
        if (Amount > 0) {
            float Fill = FMath::Clamp(Amount, 0.f, 1.f) * 92;
            Out.PushClip(FSlateClippingZone(Box(X - 47, T + 46 - Fill, 94, Fill)));
            Circle(X, T, 46, Color);
            if (Amount < 1) {
                float Half = FMath::Sqrt(FMath::Max(0.f, Fill * (92 - Fill)));
                Rect(X - Half, T + 46 - Fill, Half * 2, 2, C(1, .78f, .58f, .4f));
            }
            Out.PopClip();
        }
        Sprite(TEXT("btn_default_d"), X - 49, T - 49, 98, 98, C(1, 1, 1, .16f));
        Sprite(TEXT("btn_floating_frame"), X - 53, T - 53, 106, 106);
    };
    auto LabelPanel = [&](float X, float T, float W, float H) {
        Rect(X + 4, T + 6, W - 8, H - 10, Hue(TEXT("090909ed")));
        Sprite(TEXT("summary_pane"), X, T, W, H);
        Hit(Blocked, X, T, W, H);
    };
    Tab(0, 14, 14, 124, TEXT("重新配队"), TEXT("B"));
    Tab(2, 143, 14, 126, TEXT("战斗记录"), TEXT("L"), G.ShowLog);
    Tab(4, 1104, 16, 134, G.Sim.autoBlue ? TEXT("蓝队托管") : TEXT("手动指挥"), TEXT(""), G.Sim.autoBlue);
    Tab(ChatButton, 1246, 16, 176, TEXT("战术指令"), TEXT("Enter"));
    Hit(1, 552, 4, 336, 54);
    Sprite(TEXT("decorated_box"), 552, 4, 336, 54);
    Txt(FString::Printf(TEXT("我方   %d"), S.scores[0]), 616, 37, 16, Ice, 1, true, true);
    Txt(FString::Printf(TEXT("%d   敌方"), S.scores[1]), 824, 37, 16, Red, 1, true, true);
    FString Phase = S.winner >= 0 ? TEXT("已结束")
                    : S.paused    ? (S.step ? TEXT("已暂停") : TEXT("部署中"))
                                  : TEXT("交战中");
    Txt(FString::Printf(TEXT("第 %d 局  ·  %s"), S.round, *Phase), 720, 37, 16, S.paused ? High : Paper, 1,
        false, true);

    FString Hint;
    float Step = FMath::Min(101.f, (Y - 224) / S.size);
    for (int I = 0; I < S.size; I++) {
        const auto &F = S.units[I];
        const float X = 16, T = 78 + I * Step, H = Step - 8, W = H * .76f;
        bool Chosen = nvn::contains(G.Selected, I), Hot = Hit(10 + I, X, T, W, H);
        Rect(X, T, W, H, Ink);
        Art(FString::Printf(TEXT("portrait:%d"), F.card.face), X + 1, T + 1, W - 2, H - 2,
            F.hp ? C::White : C(.24f, .24f, .24f));
        Rect(X + 1, T + H - 22, W - 2, 21, Hue(TEXT("100804d8")));
        Sprite(Chosen ? TEXT("portrait_frame_active") : TEXT("portrait_frame_inactive"), X - 2, T - 2, W + 4,
               H + 4,
               Chosen ? High
               : Hot  ? Gold
                      : Rim);
        if (G.Owner() == I)
            Sprite(TEXT("ico_confirm"), X + W - 17, T - 7, 24, 24);
        Txt(FString::Printf(TEXT("F%d"), I + 1), X + 4, T + 16, 12, Chosen ? High : Dim, 0, false, true);
        Txt(FString::Printf(TEXT("%d/%d"), F.hp, F.maxHp), X + W / 2, T + H - 6, W < 55 ? 12 : 14,
            F.hp * 4 <= F.maxHp ? Red : Paper, 1, false, false, W - 3);
        Rect(X, T + H - 2, W, 4, Hue(TEXT("240e0a")));
        Rect(X, T + H - 2, W * F.hp / F.maxHp, 4, Hue(TEXT("ba3e36")));
        if (Hot)
            Hint = G.Name(I) + TEXT("    ") + G.Rules.Data().Characters[F.card.face].CareerName +
                   TEXT("    左键选择    Shift 加选");
    }

    // The two round controls and the bar share the same bottom anchor.
    const float B = Y - 136;
    Hit(Blocked, 210, B, 1020, 126);
    Rect(264, B + 11, 912, 109, Hue(TEXT("100b07c0")));
    Sprite(TEXT("bar_body"), 247, B, 946, 126);
    Sprite(TEXT("bar_bottom"), 381, B + 121, 678, 30);
    Rect(552, B + 23, 1, 82, Hue(TEXT("e9c37d66")));
    for (int J = -3; J <= 3; J++)
        Rect(549 + FMath::Abs(J), B + 63 + J, 7 - 2 * FMath::Abs(J), 1, Gold);
    bool HotPause = Hit(1, 1118, B + 10, 106, 106);
    Orb(1171, B + 63, Hue(S.paused ? TEXT("0a4661") : TEXT("363028")), 1);
    Txt(S.winner >= 0 ? TEXT("结束")
        : S.paused    ? (S.step ? TEXT("继续") : TEXT("开战"))
                      : TEXT("暂停"),
        1171, B + 65, 20, HotPause ? High : Paper, 1, true, true);
    Txt(TEXT("空格"), 1171, B + 87, 12, HotPause ? Gold : Dim, 1, false, true);
    if (HotPause)
        Hint = FString::Printf(TEXT("本局时间   %02d:%02d    空格切换战术暂停"), int(S.elapsed) / 60,
                               int(S.elapsed) % 60);
    int Unit = G.Inspect >= 0 && S.units[G.Inspect].hp && !S.units[G.Inspect].hidden() ? G.Inspect : G.Owner();
    const auto *F = Unit < 0 ? nullptr : &S.units[Unit];
    const bool IsMage = F && F->role == nvn::Mage;
    if (F) {
        Orb(270, B + 63, Hue(TEXT("801225")), float(F->hp) / F->maxHp);
        static const TCHAR *Crests[] = {TEXT("crest:Fighter"), TEXT("crest:Wizard"), TEXT("crest:Ranger"),
                                        TEXT("crest:Paladin")};
        Art(Crests[F->card.face / 4], 248, B + 23, 44, 44);
        Txt(FString::Printf(TEXT("%d / %d"), F->hp, F->maxHp), 270, B + 86, 16, Paper, 1, true, true);
        auto *Branch = G.Rules.Data().FindBranch(F->branch);
        auto *Career = G.Rules.Data().FindCareerByRole(F->role);
        Txt(G.Name(Unit), 342, B + 41, 22, F->side ? Red : High, 0, true);
        if (Branch)
            Txt(FString::Printf(TEXT("%d 级  %s"), F->level, *Branch->Name), 540, B + 39, 14, Paper, 2);
        Rect(342, B + 50, 198, 1, Hue(TEXT("e9c37d60")));
        if (Career)
            Txt(FString::Printf(TEXT("护甲 %d   命中 %+d   1d%d%+d"), F->ac(), F->bonus + F->training,
                                Career->Weapon, F->mainMod),
                342, B + 73, 14, Paper, 0, false, false, 198);
        FString Status = F->side ? TEXT("查看敌方   ·   Esc 返回")
                         : G.Selected.size() > 1
                             ? FString::Printf(TEXT("已选 %d 人    Tab 切换主控"), int(G.Selected.size()))
                         : F->preparing >= 0                             ? G.Caption(F->preparing)
                         : F->order.action == "cast"                     ? G.Caption(F->order.skill)
                         : F->order.action == "attack" || F->victim >= 0 ? TEXT("攻击")
                         : F->order.action == "move"                     ? TEXT("移动")
                         : F->order.action == "advance"                  ? TEXT("攻击前进")
                         : F->order.action == "follow"                   ? TEXT("跟随")
                         : F->order.action == "hold"                     ? TEXT("坚守")
                         : F->order.action == "stop"                     ? TEXT("停止")
                                                                         : TEXT("待命");
        if (F->queued)
            Status = TEXT("待执行   ") + Status;
        if (!F->pending.empty())
            Status += FString::Printf(TEXT("  +%d"), int(F->pending.size()));
        Txt(Status, 342, B + 101, 14, F->side ? Red : Ice, 0, false, false, 198);
        if (Hit(Blocked, 217, B + 10, 332, 106) && !G.ShowLog && S.winner < 0) {
            float T = B - 250;
            LabelPanel(192, T, 410, 194);
            Txt(G.Name(Unit) + TEXT("    ") + G.Rules.Data().Characters[F->card.face].CareerName, 397, T + 36,
                17, High, 1, true);
            const TCHAR *Symbols[] = {TEXT("strength"),     TEXT("dexterity"), TEXT("constitution"),
                                      TEXT("intelligence"), TEXT("wisdom"),    TEXT("charisma")};
            for (int I = 0; I < 6; I++) {
                float X = 212 + 125 * (I % 3), Top = T + 48 + I / 3 * 41;
                Sprite(FString(TEXT("ico_ability_")) + Symbols[I], X, Top, 29, 29);
                Txt(FString::Printf(TEXT("%s %d  %+d"), *G.Rules.Data().AbilityNames[I], F->scores[I],
                                    nvn::modifier(F->scores[I])),
                    X + 32, Top + 21, 14, Paper);
            }
            Txt(FString::Printf(TEXT("基础攻击 %+d    强韧 %+d    反射 %+d    意志 %+d"), F->bab, F->saves[0],
                                F->saves[1], F->saves[2]),
                397, T + 144, 14, Dim, 1);
            Txt(FString::Printf(TEXT("临时生命 %d    重击 %d–20"), F->buffer, F->crit), 397, T + 170, 14, Paper,
                1);
        }
    } else {
        Orb(270, B + 63, Ink, 1);
        Txt(TEXT("未选择单位"), 442, B + 70, 17, Dim, 1);
    }
    for (int I = 0; I < 10; I++) {
        float X = 566 + I * 54, T = B + 16;
        Sprite(TEXT("hotbar_slot_bg"), X, T, 50, 50);
        if (!F || I >= int(F->skills.size())) {
            Sprite(TEXT("hotbar_slot"), X, T, 50, 50);
            continue;
        }
        int K = F->skills[I], Direct = nvn::direct(F->role, F->level);
        bool Hot = Hit(F->side ? Blocked : 100 + K, X, T, 50, 50), Active = G.Aim == K;
        bool Empty = F->uses.contains(K) && !F->uses.at(K);
        Rect(X + 1, T + 1, 48, 48, Ink);
        if (auto *Entry = G.Rules.Data().FindSkill(K))
            Art(TEXT("skill:") + Entry->Key, X + 2, T + 2, 46, 46, Empty ? C(.32f, .28f, .25f) : C::White);
        Sprite(TEXT("hotbar_slot"), X, T, 50, 50);
        Frame(X, T, 50, 50, Hot || Active ? High : Rim);
        if (Active)
            Frame(X - 2, T - 2, 54, 54, Gold);
        if (!Empty && !F->available(K)) {
            float H = 48 * FMath::Clamp(float(F->cd.at(K) / FMath::Max(1, nvn::spell(K).cooldown)), 0.f, 1.f);
            Rect(X + 1, T + 49 - H, 48, H, C(.01f, .01f, .02f, .72f));
            Txt(FString::Printf(TEXT("%.1f"), F->cd.at(K)), X + 25, T + 34, 16, Paper, 1, true, true);
        }
        FString Label =
            F->side      ? FString::Printf(TEXT("%ds"), nvn::spell(K).cooldown)
            : I < Direct ? Keys[I].ToString()
                         : TEXT("F") + Keys[I - Direct].ToString() + Keys[F->card.book[I - Direct]].ToString();
        Rect(X + 1, T + 1, Label.Len() > 1 ? 35 : 17, 17, Hue(TEXT("080605db")));
        Txt(Label, X + 3, T + 15, Label.Len() > 1 ? 12 : 15, High);
        if (F->uses.contains(K))
            Txt(Empty ? FString(TEXT("尽")) : FString::Printf(TEXT("×%d"), F->uses.at(K)), X + 47, T + 46, 12,
                Empty ? Dim : Paper, 2, false, true);
        else if (IsMage && !nvn::contains(F->usedSpells, K))
            Txt(TEXT("瞬"), X + 47, T + 46, 12, Paper, 2, false, true);
        if (Hot)
            Hint = G.Caption(K) + FString::Printf(TEXT("     射程 %d     冷却 %d 秒"), nvn::spell(K).range,
                                                  nvn::spell(K).cooldown);
    }
    const TCHAR *Titles[] = {TEXT("攻击"), TEXT("停止"), TEXT("坚守"), TEXT("取消"), TEXT("法术阵")};
    const TCHAR *Hotkeys[] = {TEXT("A"), TEXT("S"), TEXT("H"), TEXT("Esc"), TEXT("F")};
    const TCHAR *Icons[] = {TEXT("ico_target"), TEXT(""), TEXT("ico_ac"), TEXT("ico_close_big_d")};
    for (int I = 0; I < (IsMage ? 5 : 4); I++) {
        float X = 566 + 108 * I, T = B + 76;
        bool Enabled = I == 3 || (F && !F->side);
        bool Hot = Hit(Enabled ? AdvanceButton + I : Blocked, X, T, 105, 34);
        bool Active = Enabled && (Hot || (I == 0 && G.Aim == -2) || (I == 4 && G.Book != -1));
        Sprite(Active ? TEXT("btn_hb_selected") : TEXT("btn_hb_unselected"), X, T, 105, 34,
               C(1, .92f, .82f, .86f));
        auto Color = Active ? High : Dim;
        if (I == 1) {
            Circle(X + 20, T + 17, 9, Color);
            Circle(X + 20, T + 17, 7, Ink);
            Rect(X + 17, T + 14, 6, 6, Color);
        } else if (I < 4)
            Sprite(Icons[I], X + 8, T + 5, 24, 24, Color);
        Txt(Titles[I], X + (I == 4 ? 18 : 36), T + 22, 13, Enabled ? Paper : Dim, 0, true);
        Txt(Hotkeys[I], X + 94, T + 22, 12, Gold, 2, true);
    }
    if (G.Book != -1 && F && !F->side && IsMage) {
        float T = B - 293;
        LabelPanel(847, T, 284, 282);
        Txt(TEXT("法术阵"), 989, T + 30, 17, High, 1, true);
        for (int Row = 0; Row < 4; Row++)
            for (int Col = 0; Col < 4; Col++) {
                int K = nvn::Book[Row][Col];
                bool Ready = nvn::contains(F->skills, K);
                float X = 876 + Col * 57, Top = T + 41 + Row * 56;
                bool Hot = Hit(Ready ? 100 + K : Blocked, X, Top, 50, 50);
                if (auto *Entry = G.Rules.Data().FindSkill(K))
                    Art(TEXT("skill:") + Entry->Key, X, Top, 50, 50, Ready ? C::White : C(.21f, .21f, .21f));
                Frame(X, Top, 50, 50, Hot || G.Book == Row ? High : Ready ? Gold : Rim);
                Txt(TEXT("F") + Keys[Row].ToString() + Keys[Col].ToString(), X + 3, Top + 15, 12,
                    Ready ? High : Dim, 0, false, true);
                if (Hot)
                    Hint = G.Caption(K) + (Ready ? TEXT("") : TEXT("   ·   未准备"));
            }
    }
    if (G.ShowLog) {
        LabelPanel(101, 66, 515, 252);
        Txt(TEXT("战斗记录"), 358, 98, 17, High, 1, true);
        int Row = 0;
        for (int I = 0; I < FMath::Min(8, int(S.history.size())); I++)
            Txt(FString(UTF8_TO_TCHAR(S.history[I].c_str())).Left(42), 125, 126 + Row++ * 24, 14, Paper, 0,
                false, false, 468);
        if (S.history.empty())
            Txt(TEXT("暂无战斗记录"), 358, 200, 14, Dim, 1);
    }
    if (Hint.IsEmpty() && G.MessageTime > 0)
        Hint = G.Message;
    if (Hint.IsEmpty() && G.Aim >= 0)
        Hint = G.Caption(G.Aim) + TEXT("    左键指定目标    Esc 取消");
    if (!Hint.IsEmpty() && !G.Typing && S.winner < 0) {
        float W = FMath::Clamp(float(Measure->Measure(Hint, G.Page->FontFor(16)).X + 64), 274.f, 940.f);
        float X = 720 - W * .5f;
        Rect(X, B - 44, W, 40, Hue(TEXT("120e0bf5")));
        Frame(X, B - 44, W, 40, Rim);
        Txt(Hint, 720, B - 18, 16, Paper, 1, false, false, W - 32);
    }
    if (S.winner >= 0) {
        float T = Y * .5f - 104;
        Hit(Blocked, 0, 0, 1440, Y);
        Rect(0, 0, 1440, Y, C(.005f, .004f, .003f, .25f));
        LabelPanel(486, T, 468, 208);
        Sprite(TEXT("divider_levelup"), 564, T + 31, 312, 19);
        Txt(S.winner == 0   ? TEXT("我方胜利")
            : S.winner == 1 ? TEXT("敌方胜利")
                            : TEXT("平局"),
            720, T + 89, 29, High, 1, true);
        Txt(FString::Printf(TEXT("第 %d 局    ·    %02d:%02d"), S.round, int(S.elapsed) / 60,
                            int(S.elapsed) % 60),
            720, T + 121, 16, Dim, 1);
        Tab(3, 555, T + 139, 158, TEXT("再战一局"), TEXT(""), true);
        Tab(0, 727, T + 139, 158, TEXT("返回配队"), TEXT(""));
    }
}
