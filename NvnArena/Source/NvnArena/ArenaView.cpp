#include "Arena.h"
#include "NvNPlayback.h"
#include "Engine/World.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInterface.h"
#include "Dom/JsonObject.h"
#include "NiagaraFunctionLibrary.h"
#include "NiagaraComponent.h"
#include "NiagaraSystem.h"

FBodyView FArena::Spawn(const FNvnCard &Card) {
    const auto &Info = Rules.Data().Characters[Card.Face];
    const auto &W = Wardrobe[Info.bMale];
    FString Sex = Info.bMale ? TEXT("M") : TEXT("F"), Grip = Mock.GripByGroup.FindRef(Info.Group);
    auto Equip = [&](FString Slot) {
        if (auto *Found = Card.Equipment.Find(Slot))
            return *Found;
        return Gear->DefaultFor(Sex, Grip, Slot);
    };
    const auto Main = Equip(TEXT("weapon")), Off = Equip(TEXT("shield")), Helm = Equip(TEXT("helmet"));
    auto *A = World->SpawnActor<AActor>();
    auto Part = [A](const FString &N, USkeletalMeshComponent *Parent = nullptr) {
        auto *Mesh = LoadObject<USkeletalMesh>(
            nullptr, *FString::Printf(TEXT("/Game/Motion/%s/%s/SkeletalMeshes/%s.%s"), *N, *N, *N, *N));
        if (!Mesh)
            return (USkeletalMeshComponent *)nullptr;
        auto *C = NewObject<USkeletalMeshComponent>(A);
        C->SetSkeletalMeshAsset(Mesh);
        C->SetCollisionEnabled(ECollisionEnabled::NoCollision);
        if (Parent)
            C->SetupAttachment(Parent);
        else
            A->SetRootComponent(C);
        C->RegisterComponent();
        return C;
    };
    auto Armor = Equip(TEXT("armor"));
    auto Outfits = W->GetObjectField(TEXT("outfit"));
    if (!Outfits->HasField(Armor))
        Armor = Info.bMale ? TEXT("Myrmidon_FIRE") : TEXT("ElfPally");
    auto *Body = Part(Outfits->GetObjectField(Armor)->GetStringField(TEXT("name")));
    if (!Body) {
        A->Destroy();
        return {};
    }
    auto *Head =
        Part(W->GetObjectField(TEXT("face"))->GetObjectField(Info.Head)->GetStringField(TEXT("name")), Body);
    auto Attach = [A, Body](const TArray<TSharedPtr<FJsonValue>> &Parts) {
        for (auto &V : Parts) {
            auto D = V->AsObject();
            auto N = D->GetStringField(TEXT("part")), M = D->GetStringField(TEXT("mat"));
            auto *Piece = NewObject<UStaticMeshComponent>(A);
            Piece->SetStaticMesh(
                LoadObject<UStaticMesh>(nullptr, *FString::Printf(TEXT("/Game/Motion/Weapons/%s.%s"), *N, *N)));
            Piece->SetMaterial(0, LoadObject<UMaterialInterface>(
                                      nullptr, *FString::Printf(TEXT("/Game/Motion/Fabrics/%s.%s"), *M, *M)));
            Piece->SetCollisionEnabled(ECollisionEnabled::NoCollision);
            Piece->SetupAttachment(Body, FName(*D->GetStringField(TEXT("bone"))));
            Piece->RegisterComponent();
        }
    };
    auto Socket = [&](FString Group, FString Key) {
        auto D = W->GetObjectField(Group);
        if (Key.IsEmpty() || !D->HasField(Key))
            return false;
        Attach(D->GetArrayField(Key));
        return true;
    };
    if (W->HasField(TEXT("collar")))
        Attach(W->GetArrayField(TEXT("collar")));
    Socket(TEXT("right"), Main);
    Socket(TEXT("left"), Off);
    auto *Hair = Socket(TEXT("helmet"), Helm)
                     ? nullptr
                     : Part(W->GetObjectField(TEXT("hair"))->GetStringField(TEXT("name")), Body);
    FString Role = Info.Career == nvn::Warrior  ? TEXT("Warrior")
                   : Info.Career == nvn::Mage   ? TEXT("Mage")
                   : Info.Career == nvn::Ranger ? TEXT("Ranger")
                                                : TEXT("Paladin");
    if (Info.bMale)
        Role = TEXT("Male") + Role;
    auto *Lib = LoadObject<UNvNMotionSet>(
        nullptr, *FString::Printf(TEXT("/Game/Motion/Native/DA_%s.DA_%s"), *Role, *Role));
    auto *BP = LoadClass<UAnimInstance>(
        nullptr, *FString::Printf(TEXT("/Game/Motion/Native/ABP_NvN_%s.ABP_NvN_%s_C"), *Sex, *Sex));
    auto *P = NewObject<UNvNPlayback>(A);
    P->MainHand = FName(*Main);
    P->OffHand = FName(*Off);
    P->EnableGrip = true;
    if (!P->PlayClip(Lib, TEXT("Idle1"), 0) || !P->Present(Body, BP, Head, Hair)) {
        UE_LOG(LogTemp, Error, TEXT("I1: rig %s %s %s"), *Role, *Armor, *P->Failure);
        A->Destroy();
        return {};
    }
    P->SetRunning(!Playing);
    return {A, P};
}

void FArena::Preview() {
    auto &C = Model->Card();
    FString Key = FString::FromInt(C.Face);
    for (auto &KV : C.Equipment)
        Key += TEXT("|") + KV.Key + TEXT("=") + KV.Value;
    if (Key != PreviewKey) {
        ClearViews();
        Bodies.Add(Spawn(C));
        PreviewKey = Key;
    }
    if (Bodies.Num() && Bodies[0].Actor)
        Bodies[0].Actor->SetActorRotation(
            FRotator(0, -90 + FMath::RadiansToDegrees(Model->Yaw - Mock.YawDefault), 0));
}
void FArena::ClearViews() {
    for (auto &B : Bodies)
        if (IsValid(B.Actor))
            B.Actor->Destroy();
    for (auto &I : Impacts)
        if (auto *C = I.FX.Get())
            C->DestroyComponent();
    for (auto &I : Flights)
        if (auto *C = I.FX.Get())
            C->DestroyComponent();
    Flights.Reset();
    Bodies.Reset();
    Impacts.Reset();
    Previous.Reset();
    PreviewKey.Empty();
    Numbers.Reset();
}
void FArena::Sync(double Elapsed, float Alpha) {
    for (const auto &F : State().units) {
        auto &B = Bodies[F.id];
        if (!B.Player)
            continue;
        auto *P = B.Player;
        auto Pos = Previous[F.id] + (F.pos - Previous[F.id]) * Alpha;
        B.Actor->SetActorLocationAndRotation(
            Point(Pos), FRotator(0, 180 - FMath::RadiansToDegrees(FMath::Atan2(F.facing.y, F.facing.x)), 0));
        B.Actor->SetActorHiddenInGame(F.side && F.hidden() && F.hp > 0);
        const int Cast = F.preparing != -1 ? F.preparing : F.casting;
        int Act = !F.hp                             ? -2
                  : F.preparing != -1 || F.pose > 0 ? (Cast >= 0 ? 10 + Cast : 2 + F.attackIndex)
                  : F.velocity.sq() > 1             ? 1
                                                    : 0;
        if (B.Action != Act || B.Motion != F.motionId) {
            FName Clip = Act == -2 ? TEXT("Death") : Act == 1 ? TEXT("Run") : TEXT("Idle1");
            if (Act >= 10)
                Clip = Clips.FindRef(Cast);
            else if (Act >= 2)
                Clip = FName(*FString::Printf(TEXT("Attack%d"), Act - 1));
            if (!P->Library->Find(Clip))
                Clip = Act == 1 ? TEXT("Run_Base1") : TEXT("Attack1");
            P->PlayClip(P->Library, Clip, Act == -2 ? .04f : .095f);
            P->EndMode = Act == 0 || Act == 1 ? TEXT("loop") : TEXT("stop");
            B.Motion = F.motionId;
            B.Action = Act;
        }
        if (Elapsed > 0) {
            P->SetRunning(true);
            P->Advance(float(Elapsed));
        }
        P->SetRunning(false);
    }
    SyncFlights();
    Impacts.RemoveAll([&](const FImpact &I) {
        auto *C = I.FX.Get();
        if (!C)
            return true;
        const float Age = State().elapsed + Outro - I.Birth;
        if (Age > I.Life) {
            C->DestroyComponent();
            return true;
        }
        if (I.Follow >= 0)
            C->SetWorldLocation(Point(State().units[I.Follow].pos, I.Height));
        C->SetDesiredAge(Age);
        C->SetPaused(State().paused);
        return false;
    });
    Numbers.RemoveAll([&](const FNumber &N) { return State().elapsed + Outro - N.Birth > 1.05; });
}
UNiagaraComponent *FArena::Particle(const FString &Path, FVector At) {
    if (NoFX)
        return nullptr;
    auto *Asset = LoadObject<UNiagaraSystem>(
        nullptr, *(TEXT("/Game/") + Path + TEXT(".") + FPaths::GetCleanFilename(Path)));
    if (!Asset)
        return nullptr;
    auto *C = UNiagaraFunctionLibrary::SpawnSystemAtLocation(
        World, Asset, At, FRotator::ZeroRotator, FVector::OneVector, false, false, ENCPoolMethod::None, false);
    if (!C)
        return nullptr;
    C->SetForceSolo(true);
    C->SetAgeUpdateMode(ENiagaraAgeUpdateMode::DesiredAge);
    C->SetSeekDelta(1.f / 60);
    C->Activate(true);
    return C;
}
void FArena::Effect(const FString &Path, nvn::Vec Pos, float Height, float Life, int Follow) {
    if (auto *C = Particle(Path, Point(Pos, Height)))
        Impacts.Add({C, State().elapsed, Life, Follow, Height});
}

// Shots have no stable presentation ID. Match volleys from the tail, so the
// leading missile can disappear on contact without restarting its followers.
void FArena::SyncFlights() {
    if (NoFX)
        return;
    TArray<FFlight> Next;
    for (auto It = State().shots.rbegin(); It != State().shots.rend(); ++It) {
        auto &M = *It;
        if (M.delay > nvn::Eps || M.skill < 0 || State().winner != -1)
            continue;
        int Index = Flights.IndexOfByPredicate(
            [&](const FFlight &F) { return F.From == M.from && F.To == M.to && F.Skill == M.skill; });
        FVector At = Point(M.pos, 92);
        FFlight Item{nullptr, State().elapsed, M.from, M.to, M.skill};
        if (Index != INDEX_NONE) {
            Item = Flights[Index];
            Flights.RemoveAt(Index);
        } else {
            auto Path = M.skill == nvn::Magic ? TEXT("LSFX/NS_magic_missile_flight")
                        : M.skill == nvn::Net ? TEXT("OriginalFX/NS_WC_net_flight")
                                              : TEXT("OriginalFX/NS_WC_dart_fx");
            Item.FX = Particle(Path, At);
        }
        if (auto *C = Item.FX.Get()) {
            C->SetWorldLocationAndRotation(At, (Point(State().units[M.to].pos, 92) - At).Rotation());
            C->SetDesiredAge(float(State().elapsed - Item.Birth));
            C->SetPaused(State().paused);
            Next.Add(Item);
        }
    }
    for (auto &F : Flights)
        if (auto *C = F.FX.Get())
            C->DestroyComponent();
    Flights = MoveTemp(Next);
}
void FArena::Process(const nvn::Event &E) {
    if (E.match != State().match || E.round != Round || int64(E.sequence) <= LastEvent)
        return;
    LastEvent = E.sequence;
    if (Checking)
        Journal += FString::Printf(TEXT("event %llu %d %llu %llu %s %d %d %d %d\n"), E.match, E.round, E.step,
                                   E.sequence, UTF8_TO_TCHAR(E.kind.c_str()), E.actor, E.target, E.skill,
                                   E.amount.value_or(0));
    if (E.kind == "hit" || E.kind == "heal" || E.kind == "miss") {
        bool Heal = E.kind == "heal";
        auto Label = E.kind == "miss"
                         ? FString(TEXT("未中"))
                         : FString(Heal ? TEXT("+") : TEXT("-")) + FString::FromInt(E.amount.value_or(0));
        Numbers.Add({E.actor, Label, State().elapsed, Heal});
        if (E.kind == "hit") {
            Hits++;
            Damage += E.amount.value_or(0);
        }
    }
    if (E.kind == "projectile_arrived") {
        ++Arrivals;
        if (E.point && E.skill >= 0)
            Effect(E.skill == nvn::Net ? TEXT("OriginalFX/NS_WC_net_fx") : TEXT("LSFX/NS_magic_missile_impact"),
                   *E.point, 86, .8f);
    }
    if (E.kind == "skill_contact" && E.point) {
        if (E.skill == nvn::Cleave)
            Effect(TEXT("LSFX/NS_cleave_impact"), *E.point, 80, .6f);
        if (E.skill == nvn::DivineSmite)
            Effect(TEXT("LSFX/NS_smite_impact"), *E.point, 80, .8f);
    }
    if (E.kind != "skill_released" || !E.origin || !E.point)
        return;
    ++Releases;
    static const TMap<int, FString> Effects = {{6, TEXT("cleave_slash")},
                                               {8, TEXT("second_wind_chest")},
                                               {11, TEXT("grease_impact")},
                                               {13, TEXT("enlarge_root")},
                                               {18, TEXT("heal_chest")},
                                               {20, TEXT("SkillFX/NS_Judgment")},
                                               {21, TEXT("SkillFX/NS_Charge")},
                                               {22, TEXT("SkillFX/NS_Mutagen")},
                                               {23, TEXT("SkillFX/NS_Overload")},
                                               {24, TEXT("OriginalFX/NS_WC_fan")},
                                               {25, TEXT("SkillFX/NS_ShadowKnife")},
                                               {26, TEXT("invis_impact")},
                                               {27, TEXT("SkillFX/NS_Mine")},
                                               {28, TEXT("frost_impact")},
                                               {29, TEXT("web_aoe")},
                                               {30, TEXT("invis_impact")},
                                               {31, TEXT("sleet_impact")},
                                               {32, TEXT("phantasm_impact")},
                                               {33, TEXT("shield_status")},
                                               {34, TEXT("sleep_cast")},
                                               {35, TEXT("false_life_chest")},
                                               {36, TEXT("mage_armor_cast")},
                                               {37, TEXT("burn_cone")},
                                               {38, TEXT("thunder_cast")},
                                               {39, TEXT("silent_image")},
                                               {40, TEXT("misty_arrive")},
                                               {41, TEXT("mirror_image")},
                                               {42, TEXT("darkness_impact")},
                                               {43, TEXT("counterspell_success")},
                                               {44, TEXT("UnityFX/NS_U_Eruption")},
                                               {45, TEXT("haste_apply")},
                                               {46, TEXT("dispel_impact")}};
    if (auto *Path = Effects.Find(E.skill)) {
        bool Self = nvn::spell(E.skill).aim == nvn::Self || nvn::one(E.skill, {6, 21, 24, 37, 38});
        bool Floor = nvn::spell(E.skill).aim == nvn::Ground || nvn::one(E.skill, {13, 21, 40});
        Effect(Path->Contains(TEXT("/")) ? *Path : TEXT("LSFX/NS_") + *Path, Self ? *E.origin : *E.point,
               Floor ? 5 : 88, 1.6f, Self ? E.actor : -1);
    }
}
