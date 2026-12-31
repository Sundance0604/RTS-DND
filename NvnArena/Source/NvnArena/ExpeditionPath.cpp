#include "Expedition.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Components/HierarchicalInstancedStaticMeshComponent.h"
#include "Engine/StaticMesh.h"
#include "HAL/PlatformTime.h"
#include <queue>

namespace {
constexpr double Shore = 810.; // 20 cm above the measured sea level.
constexpr int Cell = 100;
FIntPoint CellOf(FVector P) {
    return {FMath::RoundToInt32(P.X / Cell), FMath::RoundToInt32(P.Y / Cell)};
}
FVector WorldAt(FIntPoint K, double Z) {
    return FVector(K.X * Cell, K.Y * Cell, Z);
}
bool Inside(FIntPoint K) {
    return K.X >= 165 && K.X <= 385 && K.Y >= -25 && K.Y <= 195;
}
struct FNode {
    FIntPoint CellId;
    int Cost, Estimate;
    bool operator<(const FNode &B) const {
        return Estimate == B.Estimate ? Cost < B.Cost : Estimate > B.Estimate;
    }
};
int Estimate(FIntPoint A, FIntPoint B) {
    const int X = FMath::Abs(A.X - B.X), Y = FMath::Abs(A.Y - B.Y);
    return 10 * FMath::Max(X, Y) + 4 * FMath::Min(X, Y);
}
} // namespace

bool FExpedition::Ground(FVector &P) const {
    FHitResult Hit;
    const FVector Top(P.X, P.Y, 50000);
    if (!Game.World->LineTraceSingleByChannel(Hit, Top, Top - FVector(0, 0, 60000), ECC_Visibility) ||
        !Hit.GetComponent() || !Hit.GetComponent()->GetClass()->GetName().Contains(TEXT("Landscape")))
        return false;
    P.Z = Hit.ImpactPoint.Z;
    return true;
}

void FExpedition::IndexObstacles() {
    // The island's decorative instances have no collision. Rasterize trunk and rock footprints once.
    for (TActorIterator<AActor> It(Game.World); It; ++It) {
        auto *Group = It->FindComponentByClass<UHierarchicalInstancedStaticMeshComponent>();
        if (!Group || !Group->GetStaticMesh())
            continue;
        const FString Name = Group->GetStaticMesh()->GetName();
        const bool Tree = Name.StartsWith(TEXT("SM_Spruce"));
        if (!Tree && !Name.StartsWith(TEXT("SM_Fault")))
            continue;
        for (int I = 0; I < Group->GetInstanceCount(); ++I) {
            FTransform T;
            if (!Group->GetInstanceTransform(I, T, true))
                continue;
            const FVector P = T.GetLocation();
            const auto K = CellOf(P);
            const double Scale = FMath::Max(T.GetScale3D().X, T.GetScale3D().Y);
            if (!Inside(K) || (!Tree && Scale < .75))
                continue;
            const double Radius = (Tree ? 32 : 105) * Scale + 65;
            const int R = FMath::CeilToInt(Radius / Cell);
            for (int X = -R; X <= R; ++X)
                for (int Y = -R; Y <= R; ++Y) {
                    auto B = K + FIntPoint(X, Y);
                    if (FVector::DistSquared2D(P, WorldAt(B, 0)) <= Radius * Radius)
                        Blocked.Add(B);
                }
        }
    }
    UE_LOG(LogTemp, Display, TEXT("S1: obstacle cells %d"), Blocked.Num());
}

double FExpedition::Height(FIntPoint K) {
    if (!Inside(K) || Blocked.Contains(K))
        return 0;
    if (const auto *Value = GroundCache.Find(K))
        return *Value;
    FVector P = WorldAt(K, 0);
    if (!Ground(P))
        return 0;
    GroundCache.Add(K, P.Z);
    return P.Z;
}

bool FExpedition::Route(FVector Start, FIntPoint Goal, TArray<FVector> &Path,
                        const TSet<FIntPoint> &Occupied, int SearchLimit) {
    const auto Origin = CellOf(Start);
    if (Occupied.Contains(Goal) || Height(Goal) < Shore || Height(Origin) < Shore)
        return false;
    std::priority_queue<FNode> Open;
    struct FRecord {
        int Cost;
        FIntPoint From;
    };
    TMap<FIntPoint, FRecord> Seen;
    Seen.Add(Origin, FRecord{0, Origin});
    Open.push({Origin, 0, Estimate(Origin, Goal)});
    while (!Open.empty() && Seen.Num() < SearchLimit) {
        const FNode N = Open.top();
        Open.pop();
        const auto A = N.CellId;
        if (N.Cost != Seen[A].Cost)
            continue;
        if (A == Goal) {
            for (auto B = A; B != Origin; B = Seen[B].From)
                Path.Add(WorldAt(B, Height(B)));
            Algo::Reverse(Path);
            if (Path.IsEmpty())
                Path.Add(WorldAt(Goal, Height(Goal)));
            return true;
        }
        const double Z = Height(A);
        for (int X = -1; X <= 1; ++X)
            for (int Y = -1; Y <= 1; ++Y) {
                if (!X && !Y)
                    continue;
                const auto B = A + FIntPoint(X, Y);
                if (Occupied.Contains(B))
                    continue;
                const double H = Height(B);
                const bool Diagonal = X && Y;
                if (H < Shore || FMath::Abs(Z - H) > (Diagonal ? 95 : 67))
                    continue;
                if (Diagonal && (Occupied.Contains({B.X, A.Y}) || Occupied.Contains({A.X, B.Y}) ||
                                 Height({B.X, A.Y}) < Shore || Height({A.X, B.Y}) < Shore))
                    continue;
                const int Cost = N.Cost + (Diagonal ? 14 : 10) + int(FMath::Abs(H - Z) / 25);
                const auto *Old = Seen.Find(B);
                if (Old && Old->Cost <= Cost)
                    continue;
                Seen.Add(B, FRecord{Cost, A});
                Open.push({B, Cost, Cost + Estimate(B, Goal)});
            }
    }
    return false;
}

bool FExpedition::CanAdvance(FWalker &W) {
    const FVector Target = W.Path[W.Next];
    const auto From = CellOf(W.Position), To = CellOf(Target);
    const bool Closed = Blocked.Contains(To) ||
        (From.X != To.X && From.Y != To.Y &&
         (Blocked.Contains({From.X, To.Y}) || Blocked.Contains({To.X, From.Y})));
    const FVector2D Leg(Target - W.Position);
    const double LengthSq = Leg.SizeSquared();
    // Reserve a whole step between grid nodes. A party member already in the corridor
    // moves first. Checking the swept segment also protects diagonal crossings.
    const bool Busy = !Closed && Party.ContainsByPredicate([&](const FWalker &Other) {
        if (&Other == &W)
            return false;
        const auto Here = CellOf(Other.Position);
        if (Here == To && From != To)
            return true;
        const FVector2D Offset(Other.Position - W.Position);
        const double Along = Offset.Dot(Leg);
        if (Along > 0 && LengthSq > 0 &&
            (Offset - Leg * FMath::Min(1., Along / LengthSq)).SizeSquared() < 90. * 90.)
            return true;
        // Do not race someone already on the way to the same cell, even when approaching
        // it from opposite sides. Party order breaks ties on simultaneous departures.
        return Other.Striding && Other.Moving() && CellOf(Other.Path[Other.Next]) == To &&
               FVector::DistSquared2D(Other.Position, Target) < LengthSq;
    });
    if (!Closed && !Busy) {
        W.WaitSteps = 0;
        return true;
    }
    ++W.WaitSteps;
    // A brief queue is cheaper than sending the whole party around a closing gate.
    // Stagger retries so that only a blocked walker changes course, retaining its order.
    const int Index = int(&W - Party.GetData());
    if ((Closed && W.WaitSteps == 1) || W.WaitSteps % 30 == 15 + Index * 3) {
        TSet<FIntPoint> Occupied;
        for (const auto &Other : Party)
            if (&Other != &W && (!Other.Moving() || (!Closed && !Other.Striding)))
                Occupied.Add(CellOf(Other.Position));
        TArray<FVector> Detour;
        const bool LongWait = W.WaitSteps >= 120;
        if (Route(W.Position, CellOf(W.Path.Last()), Detour, Occupied, LongWait ? 4096 : 384) &&
            (LongWait || Detour.Num() <= W.Path.Num() - W.Next + 4) &&
            !Detour[0].Equals(Target, .01)) {
            W.Path = MoveTemp(Detour);
            W.Next = 0;
        }
    }
    if (W.WaitSteps >= 180) {
        W.Stop();
        Notify(TEXT("前路被阻，队员已停止，请重新下令"));
    }
    return false;
}

bool FExpedition::Click(FVector2D Pixel) {
    FVector O, D;
    FHitResult Hit;
    if (!Game.PC->DeprojectScreenPositionToWorld(Pixel.X, Pixel.Y, O, D) ||
        !Game.World->LineTraceSingleByChannel(Hit, O, O + D * 100000., ECC_Visibility) ||
        !Hit.GetComponent() || !Hit.GetComponent()->GetClass()->GetName().Contains(TEXT("Landscape"))) {
        Notify(TEXT("请在可见的陆地上下令"));
        return false;
    }
    return Issue(Hit.ImpactPoint);
}

bool FExpedition::Issue(FVector Goal) {
    if (Selection.IsEmpty()) {
        Notify(TEXT("先选择队员"));
        return false;
    }
    const double Begin = FPlatformTime::Seconds();
    const auto Target = CellOf(Goal);
    if (Goal.Z < Shore || Height(Target) < Shore) {
        Notify(Inside(Target) ? TEXT("水面或障碍，无法到达") : TEXT("超出登陆区行军范围"));
        return false;
    }
    // Resolve the whole order before replacing any previous paths.
    TArray<TArray<FVector>> Plans;
    Plans.SetNum(Selection.Num());
    TArray<FIntPoint> Reserved;
    TSet<FIntPoint> Occupied;
    for (int I = 0; I < Party.Num(); ++I)
        if (!Selection.Contains(I)) {
            Reserved.Add(CellOf(Party[I].Moving() ? Party[I].Path.Last() : Party[I].Position));
            if (!Party[I].Moving())
                Occupied.Add(CellOf(Party[I].Position));
        }
    for (int J = 0; J < Selection.Num(); ++J) {
        const auto &W = Party[Selection[J]];
        const auto Ideal =
            Target + (Selection.Num() == 1 ? FIntPoint(0, 0) : FIntPoint(J < 2 ? -1 : 1, (J % 2) ? 1 : -1));
        FIntPoint Best = Ideal;
        int Score = MAX_int32;
        for (int X = -3; X <= 3; ++X)
            for (int Y = -3; Y <= 3; ++Y) {
                const auto K = Ideal + FIntPoint(X, Y);
                const int S = X * X + Y * Y;
                if (S >= Score ||
                    Reserved.ContainsByPredicate([&](FIntPoint R) { return Estimate(K, R) < 14; }) ||
                    Height(K) < Shore)
                    continue;
                Score = S;
                Best = K;
            }
        if (Score == MAX_int32 || !Route(W.Position, Best, Plans[J], Occupied)) {
            Notify(TEXT("未找到整队可通行路线，请改选近处落点"));
            return false;
        }
        Reserved.Add(Best);
    }
    for (int J = 0; J < Selection.Num(); ++J) {
        auto &W = Party[Selection[J]];
        W.Stop();
        W.Path = MoveTemp(Plans[J]);
    }
    UE_LOG(LogTemp, Display, TEXT("S1: move %d to %d,%d at step %llu, %.3f ms, cached %d"), Selection.Num(),
           Target.X, Target.Y, Step, 1000 * (FPlatformTime::Seconds() - Begin), GroundCache.Num());
    Notify(FString::Printf(TEXT("%d 人行军   ·   约 %.0f 米"), Selection.Num(),
                           FVector::Dist2D(Party[Selection[0]].Position, Goal) / 100));
    return true;
}
