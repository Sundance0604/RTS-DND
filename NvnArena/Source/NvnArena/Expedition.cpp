#include "Expedition.h"
#include "NvNPlayback.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "GameFramework/PlayerController.h"
#include "Misc/App.h"
#include "Misc/CommandLine.h"
#include "Math/RotationMatrix.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Components/DirectionalLightComponent.h"
#include "HAL/IConsoleManager.h"
#if WITH_EDITOR
#include "AssetCompilingManager.h"
#endif
#include "GameFramework/PlayerStart.h"
#include "Widgets/SOverlay.h"
#include "Framework/Application/SlateApplication.h"

int FMarchClock::Accumulate(double Seconds) {
    if (Paused || !FMath::IsFinite(Seconds) || Seconds < 0)
        return 0;
    Carry += Seconds;
    int Count = 0;
    // Keep the unprocessed balance after a hitch. The arena's clock deliberately clamps it.
    while (Count < 15 && Carry + 1.e-10 >= nvn::Dt) {
        Carry = FMath::Max(0., Carry - nvn::Dt);
        ++Count;
    }
    return Count;
}

FString FMarchClock::TimeLabel(bool Compact) const {
    const uint64 Minutes = Step % StepsPerDay * 1440 / StepsPerDay + 8 * 60;
    const uint64 Day = 1 + Step / StepsPerDay + Minutes / 1440;
    const int Hour = int(Minutes / 60 % 24), Minute = int(Minutes % 60);
    return Compact ? FString::Printf(TEXT("%llu日 %02d:%02d"), Day, Hour, Minute)
                   : FString::Printf(TEXT("第 %llu 天  %02d:%02d"), Day, Hour, Minute);
}

void FExpedition::OnFocus(bool Active) {
    if (Inactive == !Active)
        return;
    Inactive = !Active;
    SkipDelta = true;
    if (Inactive)
        Paused = true;
    else
        Notify(TEXT("已暂停，按空格继续"));
    UE_LOG(LogTemp, Display, TEXT("March focus %d at step %llu"), int(Active), Step);
}

void FExpedition::TogglePause() {
    if (Inactive || !Ready)
        return;
    Paused = !Paused;
    SkipDelta = true;
    MessageTime = 0;
}

void FExpedition::Shutdown() {
    if (Activation.IsValid() && FSlateApplication::IsInitialized())
        FSlateApplication::Get().OnApplicationActivationStateChanged().Remove(Activation);
    FinishSave(true);
}

void FExpedition::Init() {
    Testing = FParse::Param(FCommandLine::Get(), TEXT("IslandCheck"));
    ResumeTest = Testing && FParse::Param(FCommandLine::Get(), TEXT("IslandResumeCheck"));
    Campaign = FGuid::NewGuid();
    if (!Testing)
        Activation = FSlateApplication::Get().OnApplicationActivationStateChanged().AddRaw(this, &FExpedition::OnFocus);
    Game.Playing = true;
    if (auto *Grass = IConsoleManager::Get().FindConsoleVariable(TEXT("grass.Enable")))
        Grass->Set(0, ECVF_SetByCode);
    auto *Fill = NewObject<UDirectionalLightComponent>(Game.Camera);
    Fill->SetMobility(EComponentMobility::Movable);
    Fill->SetCastShadows(false);
    Fill->SetIntensity(1.6f);
    Fill->SetLightColor(FLinearColor(.76f, .86f, 1.f));
    Fill->SetWorldRotation(FRotator(-62, 150, 0));
    Fill->RegisterComponent();
    auto *Lens = Game.Camera->GetCameraComponent();
    Lens->SetFieldOfView(49);
    Game.PC->SetViewTarget(Game.Camera);
    Camera(0);
    InstallPanel();
    UE_LOG(LogTemp, Display, TEXT("S1: loading %s"), *Game.World->GetMapName());
}

void FExpedition::Fail(const TCHAR *What) {
    UE_LOG(LogTemp, Error, TEXT("S1: failed %s at frame %d step %llu"), What, Frame, Step);
    Game.Finished = true;
    FPlatformMisc::RequestExitWithStatus(false, 1);
}

bool FExpedition::Spawn() {
    FVector Origin(36200, 6200, 1013.26);
    for (TActorIterator<APlayerStart> It(Game.World); It; ++It)
        if (FVector::Dist2D(It->GetActorLocation(), Origin) < 100)
            Origin = It->GetActorLocation();
    FVector Feet[4];
    for (int I = 0; I < 4; ++I) {
        Feet[I] = Origin + FVector(I < 2 ? -100 : 100, I % 2 ? 100 : -100, 0);
        if (!Ground(Feet[I]) || Feet[I].Z < 810)
            return false;
    }
    IndexObstacles();
    for (int Role : {nvn::Warrior, nvn::Paladin, nvn::Ranger, nvn::Mage}) {
        const auto *Career = Game.Rules.Data().FindCareerByRole(Role);
        if (!Career) {
            Fail(TEXT("missing career"));
            return false;
        }
        const int Index = Party.Num();
        FWalker Walker;
        Walker.Id = FGuid::NewGuid();
        Walker.Role = Role;
        constexpr int Faces[] = {1, 14, 8, 7};
        const TCHAR *Armor[] = {TEXT("HalfPlate_A_1"), TEXT("PlateMail_A_1"), TEXT("StuddedLeather_A_0"),
                                TEXT("Bandit_A")};
        Walker.Card = Game.Rules.CareerMember(Faces[Index]);
        Walker.Card.Equipment.Add(TEXT("armor"), Armor[Index]);
        Walker.Card.Level = 3;
        Walker.Position = Feet[Index];
        if (!Game.Rules.LegalBuild(Walker.Card, Role) || Game.Rules.RoleOf(Walker.Card) != Role ||
            Game.Rules.ActiveSkills(Walker.Card).IsEmpty()) {
            Fail(TEXT("invalid expedition build"));
            return false;
        }
        auto Body = Game.Spawn(Walker.Card);
        if (!Body.Player || !Body.Actor) {
            Fail(TEXT("character assembly"));
            return false;
        }
        Game.Bodies.Add(Body);
        Party.Add(MoveTemp(Walker));
        Selection.Add(Index);
    }
    Center = Origin;
    Present(0);
    Camera(0);
    UE_LOG(LogTemp, Display, TEXT("S1: four level 3 walkers at %s"), *Origin.ToString());
    return true;
}

void FExpedition::Select(int Index, bool Add) {
    if (!Add)
        Selection.Reset();
    if (Party.IsValidIndex(Index)) {
        if (!Selection.Remove(Index))
            Selection.Add(Index);
    }
}

void FExpedition::Notify(const FString &Text) {
    Message = Text;
    MessageTime = 2.3;
}

void FExpedition::Advance() {
    ++Step;
    for (auto &W : Party) {
        W.Striding = false;
        if (!W.Moving())
            continue;
        const FVector D = W.Path[W.Next] - W.Position;
        const double Distance = D.Size2D();
        if (Distance > .1) {
            const double Heading = D.Rotation().Yaw;
            W.Yaw = FMath::FixedTurn(W.Yaw, Heading, 18.);
            // Turn in place on reversals instead of translating backwards during the turn.
            if (FMath::Abs(FMath::FindDeltaAngleDegrees(W.Yaw, Heading)) > 30.)
                continue;
        }
        const double Speed = 325 * nvn::Dt;
        const FVector Next = Distance <= Speed ? W.Path[W.Next] : W.Position + D * (Speed / Distance);
        if (!CanAdvance(W))
            continue;
        if (Testing)
            LastTravel[&W - Party.GetData()] = (Next - W.Position).GetSafeNormal2D();
        W.Position = Next;
        if (Distance <= Speed) {
            ++W.Next;
            if (!W.Moving())
                W.Arrival = Step;
        }
        W.Striding = W.Moving() && Distance > .1;
    }
}

void FExpedition::Present(double Dt) {
    for (int I = 0; I < Party.Num(); ++I) {
        auto &W = Party[I];
        auto &B = Game.Bodies[I];
        auto *P = B.Player;
        FVector Location = W.Position;
        if (W.Moving())
            Ground(Location);
        // Imported NvN rigs look down local -Y. Keep simulation headings in UE's +X convention.
        B.Actor->SetActorLocationAndRotation(Location, FRotator(0, W.Yaw + 90., 0));
        int Action = W.Striding ? 1 : 0;
        if (B.Action != Action) {
            FName Clip = Action ? TEXT("Run") : TEXT("Idle1");
            if (Action && !P->Library->Find(Clip))
                Clip = TEXT("Run_Base1");
            P->PlayClip(P->Library, Clip, .12f);
            P->EndMode = TEXT("loop");
            B.Action = Action;
        }
        P->SetRunning(true);
        P->Advance(float(Dt));
        P->SetRunning(false);
    }
}

void FExpedition::MoveCamera(double Forward, double Right) {
    const FRotator R(0, Yaw, 0);
    Center += R.Vector() * Forward + FRotationMatrix(R).GetUnitAxis(EAxis::Y) * Right;
    Center.X = FMath::Clamp(Center.X, 16500., 38500.);
    Center.Y = FMath::Clamp(Center.Y, -2500., 19500.);
    Ground(Center);
    Follow = false;
}

void FExpedition::Camera(double Dt) {
    if (Follow && !Selection.IsEmpty()) {
        FVector Focus = FVector::ZeroVector;
        for (int Index : Selection)
            Focus += Party[Index].Position;
        Focus /= double(Selection.Num());
        Center = Dt > 0 ? FMath::VInterpTo(Center, Focus, Dt, 6.) : Focus;
    }
    FRotator R(-46, Yaw, 0);
    Game.Camera->SetActorLocationAndRotation(Center + FVector(0, 0, 75) - R.Vector() * Zoom, R);
}

void FExpedition::Tick(float Dt) {
    ++Frame;
    if (!Ready) {
        if (Frame > 600) {
            Fail(TEXT("landing ground unavailable"));
            return;
        }
        if (Frame % 5 != 0 || !Spawn())
            return;
        Ready = true;
#if WITH_EDITOR
        if (Testing)
            FAssetCompilingManager::Get().FinishAllCompilation();
#endif
        if (Testing && FParse::Param(FCommandLine::Get(), TEXT("MarchAudit"))) {
            RunMarchAudit();
            return;
        }
        FSlateApplication::Get().SetKeyboardFocus(Game.Overlay->GetChildren()->GetChildAt(0));
        RefreshSlot();
        if (Testing && !CheckClock()) {
            Fail(TEXT("clock or focus"));
            return;
        }
        if (ResumeTest) {
            TestKey(EKeys::F9);
            if (Paused || !Party[0].Moving()) {
                Fail(TEXT("restart load"));
                return;
            }
            Stage = 4;
        } else if (!Testing) {
            Notify(TEXT("F5 保存   F6 换档位   F9 读取"));
        }
        return;
    }
    FinishSave(false);
    if (MessageTime > 0)
        MessageTime -= Dt;
    if (!Testing)
        OnFocus(FApp::HasFocus());
    const bool Skip = SkipDelta;
    SkipDelta = false;
    if (!Inactive && !Skip) {
        const int Steps = Accumulate(Testing ? nvn::Dt * 6 : double(Dt));
        for (int I = 0; I < Steps; ++I)
            Advance();
        if (Steps)
            Present(Steps * nvn::Dt);
    }
    Camera(Testing ? .1 : Dt);
    if (Testing)
        Check();
}

bool FExpedition::CheckClock() {
    FMarchClock Test;
    if (Test.Accumulate(.5) != 15 || Test.Accumulate(0) != 15 || Test.Accumulate(0) != 0)
        return false;
    Test.Step = StepsPerDay * 2 / 3;
    if (Test.TimeLabel() != TEXT("第 2 天  00:00"))
        return false;
    for (bool Manual : {false, true}) {
        Paused = Manual;
        OnFocus(false);
        const double Before = Carry;
        if (!Paused || Accumulate(45.) || Carry != Before)
            return false;
        OnFocus(true);
        if (!Paused || Accumulate(45.) || Carry != Before)
            return false;
        TogglePause();
        if (Paused || !SkipDelta)
            return false;
    }
    SkipDelta = false;
    UE_LOG(LogTemp, Display, TEXT("S1: clock rollover, backlog and focus pause passed"));
    return true;
}

bool FExpedition::CheckFacing() const {
    for (int I = 0; I < Party.Num(); ++I) {
        const auto &W = Party[I];
        const FVector Facing = -Game.Bodies[I].Actor->GetActorRightVector();
        if (Facing.Dot(FRotator(0, W.Yaw, 0).Vector()) < .999 ||
            (W.Striding && !LastTravel[I].IsNearlyZero() && Facing.Dot(LastTravel[I]) < .866))
            return false;
    }
    return true;
}

void FExpedition::TestKey(const FKey &Key) {
    auto Panel = Game.Overlay->GetChildren()->GetChildAt(0);
    Panel->OnKeyDown(Panel->GetCachedGeometry(), FKeyEvent(Key, FModifierKeysState(), 0, false, 0, 0));
}

void FExpedition::Check() {
    if (!CheckFacing()) {
        Fail(TEXT("direction of travel"));
        return;
    }
    if (Frame > 1500) {
        Fail(TEXT("march timeout"));
        return;
    }
    auto Stopped = [&]() { return !Party.ContainsByPredicate([](const FWalker &W) { return W.Moving(); }); };
    if (Stage == 0 && (Frame == 48 || Frame == 54)) {
        TestKey(EKeys::H);
    } else if (Stage == 0 && Frame == 51) {
        Game.Shot(TEXT("S1-guide"));
    } else if (Stage == 0 && Frame >= 60) {
        Game.Shot(TEXT("S1-landing"));
        Stage = 1;
    } else if (Stage == 1 && Frame >= 65) {
        Game.FreezeStep = Step;
        FVector Goal(35500, 6200, 0);
        FVector2D Pixel;
        if (!Ground(Goal) || !Game.PC->ProjectWorldLocationToScreen(Goal, Pixel) || !CheckControls(Pixel) ||
            Issue(FVector(37400, 6200, 720))) {
            Fail(TEXT("terrain pick or sea rejection"));
            return;
        }
        Stage = 2;
    } else if (Stage == 2 && Frame >= 70) {
        if (Game.FreezeStep != Step || !Issue(FVector(29000, 5000, 1700))) {
            Fail(TEXT("pause or change order to camp"));
            return;
        }
        Paused = false;
        Stage = 3;
    } else if (Stage == 3 && Frame == 80) {
        // Compare opposite directions on the open beach, clear of the forest canopy.
        Game.Shot(TEXT("S1-forward"));
    } else if (Stage == 3 && Party[0].Position.X < 34500) {
        Game.Shot(TEXT("S1-march"));
        TestKey(EKeys::F5);
        Stage = 4;
    } else if (Stage == 4 && Stopped()) {
        if (!CheckPersistence()) {
            Fail(TEXT("world persistence"));
            return;
        }
        for (const auto &W : Party)
            if (FVector::Dist2D(W.Position, FVector(29000, 5000, 0)) > 600) {
                Fail(TEXT("camp arrival"));
                return;
            }
        if (!ResumeTest)
            Game.Shot(TEXT("S1-camp"));
        Select(2, false);
        if (!Issue(FVector(29500, 5400, 1700))) {
            Fail(TEXT("individual order"));
            return;
        }
        Stage = 5;
    } else if (Stage == 5 && Stopped()) {
        if (Party[2].Order != 3 || Party[0].Order != 2) {
            Fail(TEXT("individual control"));
            return;
        }
        Selection = {0, 1, 2, 3};
        if (!Issue(FVector(36200, 6200, 888))) {
            Fail(TEXT("return path"));
            return;
        }
        Stage = 6;
    } else if (Stage == 6 && !ResumeTest && Frame == 574) {
        Game.Shot(TEXT("S1-return"));
    } else if (Stage == 6 && Stopped()) {
        for (const auto &W : Party) {
            FVector P = W.Position;
            if (!Ground(P) || FMath::Abs(P.Z - W.Position.Z) > 3 ||
                FVector::Dist2D(P, FVector(36200, 6200, 0)) > 500) {
                Fail(TEXT("return position"));
                return;
            }
        }
        UE_LOG(LogTemp, Display, TEXT("S1: PASS spawn pick pause reroute camp scout return step %llu"), Step);
        Game.Finished = true;
        FPlatformMisc::RequestExitWithStatus(false, 0);
    }
}
