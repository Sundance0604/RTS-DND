#include "Expedition.h"
#include "Camera/PlayerCameraManager.h"
#include "Components/HierarchicalInstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

namespace {
FIntPoint CellAt(FVector P) {
    return {FMath::RoundToInt32(P.X / 100.), FMath::RoundToInt32(P.Y / 100.)};
}

struct FRunStats {
    FString Name;
    TArray<FString> Errors;
    int BlockedSteps = 0, NearSteps = 0, OverlapSteps = 0, GateConflict = 0;
    int FirstMove = 0, LongestWait = 0, Wait[4]{};
    uint64 Orders[4]{};
    FVector Goals[4]{};
    double MinSep = MAX_dbl, Spread = 0, Meters[4]{};
    void Require(bool Ok, const TCHAR *Reason) {
        if (!Ok)
            Errors.AddUnique(Reason);
    }
};
}

// Run the real order planner and fixed-step movement in a disposable copy. No rendering,
// disk saves or clicks in the player's game. World coordinates are centimetres, cells metres.
struct FMarchAudit {
    FExpedition &Source;
    FExpedition M;
    FRunStats R;
    FIntPoint Pad{};
    int Total = 0, Failed = 0, Warnings = 0;
    FString Results = TEXT("case,status,reason,steps,first_move,max_wait,min_cm,spread_cm,under90_steps,overlap_steps,blocked_steps,gate_conflict_steps,m0,m1,m2,m3\n");
    FString Trace = TEXT("case,step,unit,x_cm,y_cm,z_cm,order,next,nodes,goal_x_cm,goal_y_cm,blocked\n");
    explicit FMarchAudit(FExpedition &Live) : Source(Live), M(Live.Game) {
        M.Testing = true;
        M.Blocked = Live.Blocked;
    }

    FVector Point(FIntPoint K) {
        return FVector(100. * K.X, 100. * K.Y, M.Height(K));
    }
    void Begin(const FString &Label) {
        R = FRunStats{};
        R.Name = Label;
        M.Step = 0;
        M.Party = Source.Party;
        M.Selection = {0, 1, 2, 3};
        M.Blocked = Source.Blocked;
    }
    bool Moving() const {
        return M.Party.ContainsByPredicate([](const FWalker &W) { return W.Moving(); });
    }
    bool Pick(FVector Target) {
        M.Follow = false;
        M.Center = Target;
        M.Camera(0);
        auto *PC = M.Game.PC;
        PC->PlayerCameraManager->UpdateCamera(0);
        FVector2D Pixel;
        int Width, Height;
        PC->GetViewportSize(Width, Height);
        if (!PC->ProjectWorldLocationToScreen(Target, Pixel) || Pixel.X < 0 || Pixel.X >= Width ||
            Pixel.Y < 0 || Pixel.Y >= Height) {
            R.Require(false, TEXT("projection_failed"));
            return false;
        }
        M.Message.Reset();
        return M.Click(Pixel);
    }
    void Send(FIntPoint K, bool UseClick = false) {
        const bool Accepted = UseClick ? Pick(Point(K)) : M.Issue(Point(K));
        R.Require(Accepted, TEXT("order_rejected"));
        if (!Accepted)
            return;
        for (int I : M.Selection) {
            const auto &W = M.Party[I];
            R.Require(W.Moving() && FVector::Dist2D(W.Path.Last(), Point(K)) <= 600, TEXT("bad_goal"));
            if (W.Moving()) {
                R.Orders[I] = W.Order;
                R.Goals[I] = W.Path.Last();
            }
            if (UseClick && M.Selection.Num() == 1)
                R.Require(W.Moving() && W.Path.Last().Equals(Point(K), .1), TEXT("wrong_pick"));
            for (const auto &P : W.Path)
                R.Require(M.Height(CellAt(P)) >= 810, TEXT("invalid_waypoint"));
        }
    }
    void Sample() {
        double Closest = MAX_dbl;
        int GateCount = 0;
        bool Blocked = false;
        for (int I = 0; I < M.Party.Num(); ++I) {
            const auto &W = M.Party[I];
            const auto &P = W.Position;
            const auto Goal = W.Path.IsEmpty() ? P : W.Path.Last();
            const auto K = CellAt(P);
            const bool Hit = M.Blocked.Contains(K);
            Blocked |= Hit;
            GateCount += K == Pad;
            Trace += FString::Printf(TEXT("%s,%llu,%d,%.3f,%.3f,%.3f,%llu,%d,%d,%.1f,%.1f,%d\n"),
                *R.Name, M.Step, I, P.X, P.Y, P.Z, W.Order, W.Next, W.Path.Num(), Goal.X, Goal.Y, int(Hit));
            for (int J = 0; J < I; ++J) {
                const double Sep = FVector::Dist2D(P, M.Party[J].Position);
                Closest = FMath::Min(Closest, Sep);
                R.Spread = FMath::Max(R.Spread, Sep);
            }
        }
        R.MinSep = FMath::Min(R.MinSep, Closest);
        R.NearSteps += Closest < 90.;
        R.OverlapSteps += Closest < 1.;
        R.BlockedSteps += Blocked;
        R.GateConflict += GateCount > 1 && R.Name.StartsWith(TEXT("gate"));
    }
    void Walk(int Limit = 3600) {
        if (M.Step == 0)
            Sample();
        for (int T = 0; T < Limit && Moving(); ++T) {
            FVector Before[4];
            for (int I = 0; I < M.Party.Num(); ++I)
                Before[I] = M.Party[I].Position;
            M.Advance();
            for (int I = 0; I < M.Party.Num(); ++I) {
                const auto &W = M.Party[I];
                const double Delta = FVector::Dist2D(Before[I], W.Position);
                if (Delta > .01 && !R.FirstMove)
                    R.FirstMove = int(M.Step);
                R.Meters[I] += Delta / 100.;
                R.Require(Delta <= 325 * nvn::Dt + .001 && !W.Position.ContainsNaN(), TEXT("jump"));
                R.Wait[I] = W.Moving() && Delta < .01 ? R.Wait[I] + 1 : 0;
                R.LongestWait = FMath::Max(R.LongestWait, R.Wait[I]);
            }
            Sample();
        }
    }
    void Arrive(bool Formation = false) {
        Walk();
        R.Require(!Moving(), TEXT("timeout"));
        for (int I = 0; I < M.Party.Num(); ++I) {
            const auto &W = M.Party[I];
            // A timed-out walker clears its path. Check against the accepted order instead.
            if (R.Orders[I])
                R.Require(W.Order == R.Orders[I] && W.Arrival && W.Position.Equals(R.Goals[I], .01),
                          TEXT("missed_goal"));
            if (Formation)
                for (int J = 0; J < I; ++J)
                    R.Require(FVector::Dist2D(W.Position, M.Party[J].Position) >= 100., TEXT("shared_goal"));
        }
    }
    void Finish() {
        R.Require(!R.BlockedSteps, TEXT("entered_blocked_cell"));
        R.Require(!R.OverlapSteps, TEXT("centres_coincide"));
        R.Require(!R.GateConflict, TEXT("gate_shared"));
        R.Require(R.LongestWait < 180, TEXT("stalled_3s"));
        const bool Ok = R.Errors.IsEmpty();
        const bool Warn = Ok && R.NearSteps > 0;
        const auto Reasons = Warn ? FString(TEXT("under_yield_distance")) : FString::Join(R.Errors, TEXT("|"));
        const TCHAR *Status = Ok ? (Warn ? TEXT("WARN") : TEXT("PASS")) : TEXT("FAIL");
        ++Total;
        Failed += !Ok;
        Warnings += Warn;
        Results += FString::Printf(TEXT("%s,%s,%s,%llu,%d,%d,%.3f,%.2f,%d,%d,%d,%d,%.2f,%.2f,%.2f,%.2f\n"),
            *R.Name, Status, *Reasons, M.Step, R.FirstMove, R.LongestWait,
            R.MinSep == MAX_dbl ? -1. : R.MinSep, R.Spread, R.NearSteps, R.OverlapSteps, R.BlockedSteps,
            R.GateConflict, R.Meters[0], R.Meters[1], R.Meters[2], R.Meters[3]);
        UE_LOG(LogTemp, Display, TEXT("MarchAudit: %s %s %s"), *R.Name, Status, *Reasons);
    }

    // Pick an unobstructed 11 x 11 patch from the actual island for controlled crossings.
    bool FindPad() {
        for (int X = 365; X >= 170; --X)
            for (int Y = -20; Y <= 190; ++Y) {
                if (M.Height({X, Y}) < 810)
                    continue;
                bool Clear = true;
                for (int I = -5; I <= 5 && Clear; ++I)
                    for (int J = -5; J <= 5; ++J) {
                        const double H = M.Height({X + I, Y + J});
                        if (H < 810 ||
                            (I > -5 && FMath::Abs(H - M.Height({X + I - 1, Y + J})) > 45) ||
                            (J > -5 && FMath::Abs(H - M.Height({X + I, Y + J - 1})) > 45)) {
                            Clear = false;
                            break;
                        }
                    }
                if (Clear) {
                    Pad = {X, Y};
                    UE_LOG(LogTemp, Display, TEXT("MarchAudit: test centre %d,%d"), X, Y);
                    return true;
                }
            }
        return false;
    }
    void Place(int I, int X, int Y, double Yaw = 0.) {
        M.Party[I].Position = Point(Pad + FIntPoint(X, Y));
        M.Party[I].Yaw = Yaw;
    }
    void Lineup() {
        for (int I = 0; I < 4; ++I)
            Place(I, I < 2 ? -5 : -3, (I % 2) ? 1 : -1);
    }

    void Detour(bool Tree) {
        Begin(Tree ? TEXT("spruce") : TEXT("rock"));
        TArray<FIntPoint> Candidates;
        for (TActorIterator<AActor> It(M.Game.World); It; ++It) {
            auto *Group = It->FindComponentByClass<UHierarchicalInstancedStaticMeshComponent>();
            if (!Group || !Group->GetStaticMesh() ||
                !Group->GetStaticMesh()->GetName().StartsWith(Tree ? TEXT("SM_Spruce") : TEXT("SM_Fault")))
                continue;
            for (int I = 0; I < Group->GetInstanceCount(); ++I) {
                FTransform T;
                if (!Group->GetInstanceTransform(I, T, true))
                    continue;
                FIntPoint K = CellAt(T.GetLocation());
                if (K.X > 175 && K.X < 360 && K.Y > 0 && K.Y < 140 &&
                    (Tree || FMath::Max(T.GetScale3D().X, T.GetScale3D().Y) >= .75))
                    Candidates.Add(K);
            }
        }
        Candidates.Sort([](FIntPoint A, FIntPoint B) {
            return A.X != B.X ? A.X > B.X : A.Y < B.Y;
        });
        bool Found = false;
        M.Party.SetNum(1);
        M.Selection = {0};
        for (auto K : Candidates) {
            const auto Left = K - FIntPoint(7, 0), Right = K + FIntPoint(7, 0);
            if (M.Height(Left) < 810 || M.Height(Right) < 810)
                continue;
            Found = true;
            UE_LOG(LogTemp, Display, TEXT("MarchAudit: %s centre %d,%d"), *R.Name, K.X, K.Y);
            R.Require(M.Blocked.Contains(K), TEXT("unindexed_obstacle"));
            M.Party[0].Position = Point(Left);
            Send(Right);
            Arrive();
            R.Require(R.Meters[0] > 14., TEXT("no_detour"));
            break;
        }
        R.Require(Found, TEXT("fixture_missing"));
        Finish();
    }

    void Island() {
        Begin(TEXT("forest_roundtrip"));
        for (int I = 0; I < 3; ++I) {
            Send({290, 50});
            Arrive(true);
            Send({362, 62});
            Arrive(true);
        }
        for (const auto &W : M.Party)
            R.Require(W.Order == 6, TEXT("lost_order"));
        Finish();

        Begin(TEXT("invalid_targets"));
        Send({355, 62});
        Walk(15);
        const auto Previous = M.Party;
        FVector Sea(37400, 6200, 720);
        R.Require(!Pick(Sea) && !M.Message.IsEmpty(), TEXT("sea_pick_accepted"));
        R.Require(!M.Issue(Sea) && !M.Message.IsEmpty(), TEXT("sea_accepted"));
        R.Require(!M.Issue(FVector(39000, 6200, 2000)) && !M.Message.IsEmpty(), TEXT("outside_accepted"));
        for (int I = 0; I < 4; ++I) {
            const auto &W = M.Party[I];
            R.Require(W.Order == Previous[I].Order && W.Next == Previous[I].Next &&
                      W.Path == Previous[I].Path, TEXT("old_order_lost"));
        }
        Arrive(true);
        Finish();

        Begin(TEXT("retarget_takeover"));
        for (int I = 0; I < 12; ++I) {
            Send(I % 2 ? FIntPoint(355, 62) : FIntPoint(290, 50));
            Walk(3);
        }
        const auto Group = M.Party;
        M.Select(2, false);
        Send({362, 62});
        Arrive(true);
        for (int I = 0; I < 4; ++I) {
            const auto &W = M.Party[I];
            R.Require(W.Order == (I == 2 ? 13 : 12), TEXT("bad_order_version"));
            if (I != 2)
                R.Require(W.Path == Group[I].Path, TEXT("takeover_changed_group"));
        }
        Finish();

        Begin(TEXT("slope_roundtrip"));
        M.Party.SetNum(1);
        M.Selection = {0};
        const FVector Start = M.Party[0].Position;
        const FIntPoint Camp(290, 50);
        R.Require(Point(Camp).Z > Start.Z + 300., TEXT("insufficient_climb"));
        Send(Camp, true);
        Arrive();
        Send(CellAt(Start), true);
        Arrive();
        R.Require(M.Party[0].Position.Equals(Start, .1), TEXT("wrong_elevation"));
        Finish();
        Detour(true);
        Detour(false);
    }

    void Controlled() {
        Begin(TEXT("open_formation"));
        Lineup();
        Send(Pad + FIntPoint(4, 0));
        Arrive(true);
        R.Require(R.Spread <= 300, TEXT("formation_spread"));
        Finish();

        Begin(TEXT("cross_four"));
        const FIntPoint Starts[] = {{-4, 0}, {4, 0}, {0, -4}, {0, 4}};
        for (int I = 0; I < 4; ++I) {
            const auto K = Starts[I];
            Place(I, K.X, K.Y, FMath::RadiansToDegrees(FMath::Atan2(-double(K.Y), -double(K.X))));
        }
        for (int I = 0; I < 4; ++I) {
            M.Select(I, false);
            Send(Pad - Starts[I]);
        }
        Arrive(true);
        Finish();

        Begin(TEXT("idle_teammate"));
        Place(0, -4, 0);
        Place(1, 0, 0);
        Place(2, 3, -3);
        Place(3, 3, 3);
        M.Select(0, false);
        Send(Pad + FIntPoint(4, 0));
        Arrive(true);
        R.Require(M.Party[1].Position == Point(Pad), TEXT("stationary_moved"));
        Finish();

        Begin(TEXT("wall_detour"));
        Lineup();
        for (int Y = -2; Y <= 2; ++Y)
            M.Blocked.Add(Pad + FIntPoint(0, Y));
        Send(Pad + FIntPoint(4, 0), true);
        Arrive(true);
        Finish();

        for (bool Close : {false, true}) {
            Begin(Close ? TEXT("gate_closed_in_transit") : TEXT("gate_roundtrip"));
            Lineup();
            for (int Y = -10; Y <= 10; ++Y)
                if (Y)
                    M.Blocked.Add(Pad + FIntPoint(0, Y));
            Send(Pad + FIntPoint(4, 0));
            if (Close) {
                Walk(12);
                M.Blocked.Add(Pad);
                Walk(110);
                M.Blocked.Remove(Pad);
            }
            Arrive(true);
            if (!Close) {
                Send(Pad - FIntPoint(4, 0));
                Arrive(true);
                for (int I = 0; I < 4; ++I)
                    R.Require(CellAt(M.Party[I].Position) == Pad + FIntPoint(I < 2 ? -5 : -3, I % 2 ? 1 : -1),
                              TEXT("formation_not_restored"));
            }
            Finish();
        }

        Begin(TEXT("permanent_detour"));
        M.Party.SetNum(1);
        M.Selection = {0};
        Place(0, -4, 0);
        Send(Pad + FIntPoint(4, 0));
        Walk(10);
        M.Blocked.Add(Pad);
        Arrive();
        R.Require(R.Meters[0] > 8. && M.Party[0].Order == 1, TEXT("no_detour"));
        Finish();
    }

    bool Run() {
        Island();
        if (FindPad())
            Controlled();
        else {
            Begin(TEXT("pad"));
            R.Require(false, TEXT("no_open_patch"));
            Finish();
        }
        const FString Dir = FPaths::ProjectSavedDir() / TEXT("Tests/MarchAudit");
        const auto Encoding = FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM;
        const bool Written = FFileHelper::SaveStringToFile(Results, *(Dir / TEXT("summary.csv")), Encoding) &&
                             FFileHelper::SaveStringToFile(Trace, *(Dir / TEXT("trace.csv")), Encoding);
        UE_LOG(LogTemp, Display, TEXT("MarchAudit: %s %d passed, %d warnings, %d failed, reports written=%d"),
               Written && !Failed ? TEXT("PASS") : TEXT("FAIL"), Total - Failed - Warnings,
               Warnings, Failed, int(Written));
        return Written && !Failed;
    }
};

void FExpedition::RunMarchAudit() {
    FMarchAudit Audit(*this);
    const bool Passed = Audit.Run();
    Game.Finished = true;
    FPlatformMisc::RequestExitWithStatus(false, Passed ? 0 : 1);
}
