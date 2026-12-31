#include "Arena.h"
#include "NvNPlayback.h"
#include "Engine/World.h"
#include "Engine/AssetManager.h"
#include "Engine/StreamableManager.h"
#include "Engine/SkeletalMesh.h"
#include "Engine/StaticMesh.h"
#include "Components/SkeletalMeshComponent.h"
#include "Components/StaticMeshComponent.h"
#include "Materials/MaterialInterface.h"
#include "Dom/JsonObject.h"
#include "NiagaraFunctionLibrary.h"
#include "NiagaraComponent.h"
#include "NiagaraSystem.h"
#if WITH_EDITOR
#include "AssetCompilingManager.h"
#endif

namespace {
constexpr auto MissileFX = TEXT("CobaltVFXStarter/Niagara/Arcane/NS_CVX_Arcane_Arcane_Missiles_Arcane");
constexpr auto MissileHitFX = TEXT("CobaltVFXStarter/Niagara/Arcane/NS_CVX_Arcane_Twinkle_Hit_Arcane");
constexpr auto FireImpactFX = TEXT("CobaltVFXStarter/Niagara/Fire/NS_CVX_Fire_Fiery_Impact_Classic");
constexpr auto FireNovaFX = TEXT("EmberLight/Effects/NS_EmberFireNova");
constexpr auto HealFX = TEXT("CobaltVFXStarter/Niagara/Holy/NS_CVX_Holy_Healing_Aura_Radiant");
constexpr auto HolyBurstFX = TEXT("HolyLight/Effects/NS_HolyNova");
constexpr auto SpeedFX = TEXT("CobaltVFXStarter/Niagara/Potions/NS_CVX_Potions_Level_Up_Sapphire");
constexpr auto SpeedTrailFX = TEXT("CobaltVFXStarter/Niagara/Arcane/NS_CVX_Arcane_Arcane_Missiles_Ethereal");
UNiagaraSystem *LoadSystem(const FString &Path) {
    return LoadObject<UNiagaraSystem>(
        nullptr, *(TEXT("/Game/") + Path + TEXT(".") + FPaths::GetCleanFilename(Path)));
}
}

void FArena::PrepareSpellSystems() {
    // Let Niagara and the materials compile while the player chooses a lineup.
    for (const TCHAR *Path : {MissileFX, MissileHitFX, FireImpactFX, FireNovaFX, HealFX, HolyBurstFX,
                              SpeedFX, SpeedTrailFX}) {
        auto *System = LoadSystem(Path);
        if (!System) {
            if (Checking)
                Require(false, FString(TEXT("missing effect ")) + Path);
            continue;
        }
        SpellSystems.Add(Path, TStrongObjectPtr<UNiagaraSystem>(System));
#if WITH_EDITOR
        if (!Checking)
            System->PollForCompilationComplete();
#endif
    }
#if WITH_EDITOR
    // A cold DDC can leave short-lived effects unrendered for the entire test.
    if (Checking) {
        for (auto &Entry : SpellSystems)
            Entry.Value->WaitForCompilationComplete(true, false);
        FAssetCompilingManager::Get().FinishAllCompilation();
    }
#endif
}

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
    for (auto &B : Bodies) {
        if (auto *C = B.SpeedTrail.Get())
            C->DestroyComponent();
        if (IsValid(B.Actor))
            B.Actor->Destroy();
    }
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
        SyncSpeedTrail(B, F);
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
void FArena::SyncSpeedTrail(FBodyView &Body, const nvn::Fighter &Unit) {
    // The status can end before its timer expires (dispel or loss of concentration).
    if (NoFX)
        return;
    auto *C = Body.SpeedTrail.Get();
    const bool Active = Unit.hp > 0 && Unit.has(nvn::Quicken) && !Body.Actor->IsHidden() && State().winner < 0;
    if (!Active || Unit.velocity.sq() <= 1) {
        if (C) {
            C->DestroyComponent();
            Body.SpeedTrail.Reset();
        }
        return;
    }
    const auto Dir = Point(Unit.velocity).GetSafeNormal();
    const auto At = Body.Actor->GetActorLocation() - Dir * 28 + FVector(0, 0, 48);
    if (!C) {
        C = Particle(SpeedTrailFX, At);
        if (!C)
            return;
        C->SetWorldScale3D(FVector(.48));
        Body.SpeedTrail = C;
        Body.TrailBirth = State().elapsed;
    }
    C->SetWorldLocationAndRotation(At, Dir.Rotation());
    C->SetDesiredAge(float(State().elapsed - Body.TrailBirth));
    C->SetPaused(State().paused);
}
UNiagaraComponent *FArena::Particle(const FString &Path, FVector At) {
    if (NoFX)
        return nullptr;
    auto *Prepared = SpellSystems.Find(Path);
    auto *Asset = Prepared ? Prepared->Get() : LoadSystem(Path);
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
    if (NoFX || (Flights.IsEmpty() && State().shots.empty()))
        return;
    NextFlights.Reset(State().shots.size());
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
            Flights.RemoveAt(Index, 1, EAllowShrinking::No);
        } else {
            auto Path = M.skill == nvn::Magic ? MissileFX
                        : M.skill == nvn::Net ? TEXT("OriginalFX/NS_WC_net_flight")
                                              : TEXT("OriginalFX/NS_WC_dart_fx");
            Item.FX = Particle(Path, At);
        }
        if (auto *C = Item.FX.Get()) {
            C->SetWorldLocationAndRotation(At, (Point(State().units[M.to].pos, 92) - At).Rotation());
            C->SetDesiredAge(float(State().elapsed - Item.Birth));
            C->SetPaused(State().paused);
            NextFlights.Add(Item);
        }
    }
    for (auto &F : Flights)
        if (auto *C = F.FX.Get())
            C->DestroyComponent();
    Swap(Flights, NextFlights);
}
static FString ReleasePath(int Skill);

void FArena::PreloadMatchEffects() {
    TArray<FSoftObjectPath> Paths;
    auto Queue = [&](const FString &Path) {
        if (!Path.IsEmpty() && !SpellSystems.Contains(Path))
            Paths.AddUnique(FSoftObjectPath(TEXT("/Game/") + Path + TEXT(".") + FPaths::GetCleanFilename(Path)));
    };
    Queue(TEXT("OriginalFX/NS_WC_dart_fx"));
    Queue(TEXT("LSFX/NS_magic_missile_impact"));
    for (const auto &Unit : State().units) {
        for (int Skill : Unit.skills) {
            Queue(ReleasePath(Skill));
            if (Skill == nvn::Cleave)
                Queue(TEXT("LSFX/NS_cleave_impact"));
            if (Skill == nvn::DivineSmite)
                Queue(TEXT("LSFX/NS_smite_impact"));
            if (Skill == nvn::Net) {
                Queue(TEXT("OriginalFX/NS_WC_net_flight"));
                Queue(TEXT("OriginalFX/NS_WC_net_fx"));
            }
        }
    }
    // Keep the requested assets resident for this lineup only. Particle still handles a late load.
    PendingCompile.Reset();
    MatchAssets = UAssetManager::GetStreamableManager().RequestAsyncLoad(MoveTemp(Paths));
#if WITH_EDITOR
    WaitingForEffects = MatchAssets.IsValid();
#endif
}

void FArena::WarmNextEffect() {
#if WITH_EDITOR
    // Niagara defers editor compilation until activation. Start at most one request per frame.
    if (WaitingForEffects && MatchAssets->HasLoadCompleted()) {
        TArray<UObject *> Loaded;
        MatchAssets->GetLoadedAssets(Loaded);
        for (int Index = Loaded.Num() - 1; Index >= 0; --Index)
            if (auto *System = Cast<UNiagaraSystem>(Loaded[Index]))
                PendingCompile.Add(System);
        WaitingForEffects = false;
    }
    if (!PendingCompile.IsEmpty())
        if (auto *System = PendingCompile.Pop(EAllowShrinking::No).Get())
            System->PollForCompilationComplete();
#endif
}

void FArena::Process(const nvn::Event &E) {
    if (E.match != State().match || E.round != Round || int64(E.sequence) <= LastEvent)
        return;
    LastEvent = E.sequence;
    if (Checking || Benchmark)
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
            Effect(E.skill == nvn::Net ? TEXT("OriginalFX/NS_WC_net_fx")
                   : E.skill == nvn::Magic ? MissileHitFX : TEXT("LSFX/NS_magic_missile_impact"),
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
    if (E.skill == nvn::Fireball) {
        // Fireball resolves at the aimed ground point on release, without a simulated shot.
        Effect(FireImpactFX, *E.point, 14, 2.1f);
        if (auto *C = Particle(FireNovaFX, Point(*E.point, 5))) {
            C->SetVariableFloat(TEXT("User.Radius"), float(nvn::spell(E.skill).area));
            Impacts.Add({C, State().elapsed, 1.5, -1, 5});
        }
        return;
    }
    if (E.skill == nvn::LayHands) {
        Effect(HealFX, *E.point, 4, 1.35f, E.target);
        if (auto *C = Particle(HolyBurstFX, Point(*E.point, 6))) {
            C->SetVariableFloat(TEXT("User.Radius"), 105.f);
            Impacts.Add({C, State().elapsed, 1.2, E.target, 6});
        }
        return;
    }
    if (E.skill == nvn::Quicken) {
        Effect(SpeedFX, *E.point, 4, 1.25f, E.target);
        return;
    }
    const FString Path = ReleasePath(E.skill);
    if (!Path.IsEmpty()) {
        bool Self = nvn::spell(E.skill).aim == nvn::Self || nvn::one(E.skill, {6, 21, 24, 37, 38});
        bool Floor = nvn::spell(E.skill).aim == nvn::Ground || nvn::one(E.skill, {13, 21, 40});
        Effect(Path, Self ? *E.origin : *E.point, Floor ? 5 : 88, 1.6f, Self ? E.actor : -1);
    }
}

static FString ReleasePath(int Skill) {
    static const TMap<int, FString> Effects = {{6, TEXT("cleave_slash")},
                                               {8, TEXT("second_wind_chest")},
                                               {11, TEXT("grease_impact")},
                                               {13, TEXT("enlarge_root")},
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
                                               {46, TEXT("dispel_impact")}};
    const FString *Path = Effects.Find(Skill);
    if (!Path)
        return {};
    return Path->Contains(TEXT("/")) ? *Path : TEXT("LSFX/NS_") + *Path;
}
