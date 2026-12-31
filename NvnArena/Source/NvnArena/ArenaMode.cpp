#include "ArenaMode.h"
#include "Arena.h"
#include "ArenaBenchmark.h"
#include "Expedition.h"
#include "Modules/ModuleManager.h"
#include "Camera/CameraActor.h"
#include "Camera/CameraComponent.h"
#include "Engine/StaticMeshActor.h"
#include "Engine/StaticMesh.h"
#include "Engine/GameViewportClient.h"
#include "Engine/Engine.h"
#include "EngineUtils.h"
#include "GameFramework/PlayerController.h"
#include "Components/StaticMeshComponent.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Misc/CommandLine.h"
#include "Serialization/JsonSerializer.h"
#include "Widgets/SOverlay.h"
#include "NvnDraftPage.h"
#include "NvNPlayback.h"

IMPLEMENT_PRIMARY_GAME_MODULE(FDefaultGameModuleImpl, NvnArena, "NvnArena");

AArenaMode::AArenaMode() {
    DefaultPawnClass = nullptr;
    PrimaryActorTick.bCanEverTick = true;
}
void AArenaMode::StartPlay() {
    Super::StartPlay();
    Arena = MakeShared<FArena>();
    Arena->Init(GetWorld());
}
void AArenaMode::Tick(float Dt) {
    Super::Tick(Dt);
    if (Arena)
        Arena->Tick(Dt);
}
void AArenaMode::EndPlay(const EEndPlayReason::Type Reason) {
    if (Arena)
        Arena->Shutdown();
    Arena.Reset();
    Super::EndPlay(Reason);
}

bool FArena::Convert(const FLineup &Source, nvn::Teams &Target) const {
    if (Source.Num() != 2 || !Rules.ValidTeams(Source))
        return false;
    Target = {};
    for (int Side = 0; Side < 2; Side++)
        for (const auto &C : Source[Side]) {
            if (C.Scores.Num() != 6 || C.Feats.Num() != 3 || C.Book.Num() != 4)
                return false;
            const auto *Path = Rules.Data().FindBranch(C.Branch);
            if (!Path || C.Skills != Path->Skills)
                return false;
            auto V = nvn::member(C.Face);
            V.level = C.Level;
            V.branch = C.Branch;
            V.race = C.Race;
            V.prey = C.Prey;
            V.agent = C.Agent;
            for (int I = 0; I < 6; I++)
                V.scores[I] = C.Scores[I];
            for (int I = 0; I < 3; I++)
                V.feats[I] = C.Feats[I];
            for (int I = 0; I < 4; I++)
                V.book[I] = C.Book[I];
            for (const auto &KV : C.Equipment)
                V.equipment[TCHAR_TO_UTF8(*KV.Key)] = TCHAR_TO_UTF8(*KV.Value);
            Target[Side].push_back(V);
        }
    return nvn::valid(Target);
}
bool FArena::Save(const FLineup &Source) {
    nvn::Teams T;
    if (!Convert(Source, T))
        return false;
    auto Status = nvn::saveRoster(std::filesystem::path(*File), T);
    if (!Status.empty())
        UE_LOG(LogTemp, Warning, TEXT("I1: save %s"), UTF8_TO_TCHAR(Status.c_str()));
    return Status.empty();
}
bool FArena::Load(FLineup &Target) {
    auto R = nvn::loadRoster(std::filesystem::path(*File));
    if (!R.error.empty()) {
        Model->Notice = UTF8_TO_TCHAR(R.error.c_str());
        return false;
    }
    FLineup Dest;
    Dest.SetNum(2);
    for (int Side = 0; Side < 2; Side++)
        for (const auto &V : R.teams[Side]) {
            auto C = Rules.CareerMember(V.face);
            C.Level = V.level;
            C.Branch = V.branch;
            C.Race = V.race;
            C.Prey = V.prey;
            C.Agent = V.agent;
            C.Scores.Reset();
            C.Feats.Reset();
            C.Book.Reset();
            C.Skills.Reset();
            for (int N : V.scores)
                C.Scores.Add(N);
            for (int N : V.feats)
                C.Feats.Add(N);
            for (int N : V.book)
                C.Book.Add(N);
            for (int N : nvn::Paths[V.branch])
                C.Skills.Add(N);
            for (auto &KV : V.equipment)
                C.Equipment.Add(UTF8_TO_TCHAR(KV.first.c_str()), UTF8_TO_TCHAR(KV.second.c_str()));
            Dest[Side].Add(C);
        }
    if (!Rules.ValidTeams(Dest))
        return false;
    Target = MoveTemp(Dest);
    return true;
}
void FArena::Init(UWorld *InWorld) {
    World = InWorld;
    PC = World->GetFirstPlayerController();
    Checking = FParse::Param(FCommandLine::Get(), TEXT("I1Check"));
    if (FParse::Param(FCommandLine::Get(), TEXT("NvnExpedition")))
        Expedition = MakeShared<FExpedition>(*this);
    if (FParse::Param(FCommandLine::Get(), TEXT("NvnPerf")))
        Benchmark = MakeShared<FArenaBenchmark>();
    NoFX = FParse::Param(FCommandLine::Get(), TEXT("I1NoFX"));
    Data = FPaths::ConvertRelativePathToFull(FPaths::ProjectContentDir() / TEXT("GameData"));
    File = FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir() /
                                             (Checking || Benchmark || Expedition ? TEXT("Tests/I1.roster") : TEXT("Teams/NvN.roster")));

    if (!Rules.Load(Data / TEXT("nvn_rules.json"), Error) ||
        !Mock.Load(Data / TEXT("nvn_mock.json"), Error)) {
        UE_LOG(LogTemp, Error, TEXT("I1: %s"), *Error);
        FPlatformMisc::RequestExitWithStatus(false, 2);
        Finished = true;
        return;
    }
    for (int B = 0; B < 2; B++) {
        FString Raw;
        if (!FFileHelper::LoadFileToString(Raw,
                                           *(Data / (B ? TEXT("wardrobe_M.json") : TEXT("wardrobe_F.json")))) ||
            !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Raw), Wardrobe[B])) {
            UE_LOG(LogTemp, Error, TEXT("I1: missing wardrobe"));
            Finished = true;
            FPlatformMisc::RequestExitWithStatus(false, 2);
            return;
        }
    }
    FString Raw;
    TArray<TSharedPtr<FJsonValue>> Cues;
    FFileHelper::LoadFileToString(Raw, *(Data / TEXT("skill_cues.json")));
    FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Raw), Cues);
    for (auto &V : Cues) {
        auto J = V->AsObject();
        Clips.Add(int(J->GetNumberField(TEXT("id"))), FName(*J->GetStringField(TEXT("clip"))));
    }
    for (int Id : {7, 9, 23, 26, 33, 35, 40, 41})
        Clips.Add(Id, TEXT("Spell2"));
    for (int Id : {8, 22})
        Clips.Add(Id, TEXT("Channel_Wndup"));
    Clips.Add(43, TEXT("Spell1"));
    if (!NoFX && !Expedition)
        PrepareSpellSystems();
    // The Match export includes six still figures. Remove only their components from this game world.
    int Hidden = 0;
    for (TActorIterator<AStaticMeshActor> It(World); !Expedition && It; ++It) {
        UStaticMesh *Mesh = It->GetStaticMeshComponent()->GetStaticMesh();
        if (!Mesh)
            continue;
        auto Key = Mesh->GetName();
        if (Key.StartsWith(TEXT("SM_")) && Key.Len() == 6 && Key.Right(3).IsNumeric()) {
            int Index = FCString::Atoi(*Key.Right(3));
            if (Index >= 10 && Index <= 89) {
                It->SetActorHiddenInGame(true);
                It->SetActorEnableCollision(false);
                ++Hidden;
            }
        }
    }
    UE_LOG(LogTemp, Display, TEXT("I1: static parts hidden %d, spell clips %d"), Hidden, Clips.Num());
    Camera = World->SpawnActor<ACameraActor>();
    Camera->GetCameraComponent()->bConstrainAspectRatio = false;
    PC->bAutoManageActiveCameraTarget = false;
    PC->bShowMouseCursor = true;
    PC->SetInputMode(FInputModeGameAndUI().SetHideCursorDuringCapture(false).SetLockMouseToViewportBehavior(
        EMouseLockMode::DoNotLock));
    Gear = MakeUnique<FNvnMockGearCatalog>(Mock);
    Model = MakeUnique<FNvnDraftModel>(Rules, Mock, *this, *Gear);
    if (!Checking && !Benchmark && !Expedition)
        Load(Model->Teams);
    Page = SNew(SNvnDraftPage).Rules(&Rules).Mock(&Mock).Model(Model.Get()).Gear(Gear.Get()).Preview(this);
    if (Expedition) {
        Expedition->Init();
        return;
    }
    InstallHUD(*this);
    if (FParse::Param(FCommandLine::Get(), TEXT("I1Quick")))
        Enter();
}
void FArena::Shutdown() {
    if (Expedition)
        Expedition->Shutdown();
    if (GEngine && GEngine->GameViewport) {
        if (Page && !Expedition)
            GEngine->GameViewport->RemoveViewportWidgetContent(Page.ToSharedRef());
        if (Overlay)
            GEngine->GameViewport->RemoveViewportWidgetContent(Overlay.ToSharedRef());
    }
}
void FArena::Enter() {
    Model->bEntered = false;
    nvn::Teams T;
    if (!Convert(Model->Teams, T) || !Sim.configure({T, 42, uint64(NextMatch++)})) {
        Model->Notice = TEXT("阵容未通过战斗规则校验");
        return;
    }
    Playing = true;
    Sim.autoNext = false;
    Sim.autoBlue = false;
    Groups.Reset();
    Pan = {0, 0};
    Width = State().size >= 5 ? 2200 : State().size == 1 ? 1610 : 1900;
    ShowArena(*this, true);
    if (!NoFX)
        PreloadMatchEffects();
    ResetRound();
}
void FArena::ResetRound() {
    ClearViews();
    Round = State().round;
    Clock.reset();
    Outro = 0;
    Aim = Book = Inspect = -1;
    Selected = {0};
    ShowLog = false;
    Message.Empty();
    Hits = Releases = Arrivals = Damage = 0;
    LastHP = 0;
    for (const auto &F : State().units) {
        Bodies.Add(Spawn(Model->Teams[F.side][F.id % State().size]));
        Previous.Add(F.pos);
        LastHP += F.hp;
    }
    UE_LOG(LogTemp, Display, TEXT("I1: match %llu round %d roster %d"), State().match, Round, State().size);
    LastEvent = 0;
    Sync(0, 1);
    UpdateCamera();
}
void FArena::Return() {
    MatchAssets.Reset();
    WaitingForEffects = false;
    PendingCompile.Reset();
    ToggleChat(false);
    Playing = false;
    Model->bEntered = false;
    ClearViews();
    Selected.clear();
    Groups.Reset();
    Message.Empty();
    ShowArena(*this, false);
}
void FArena::UpdateCamera() {
    auto *C = Camera->GetCameraComponent();
    C->bOverrideAspectRatioAxisConstraint = true;
    C->SetAspectRatioAxisConstraint(EAspectRatioAxisConstraint::AspectRatio_MaintainXFOV);
    if (!Playing) {
        C->SetProjectionMode(ECameraProjectionMode::Perspective);
        C->SetFieldOfView(42);
        Camera->SetActorLocationAndRotation({-562, -24, 152}, FRotator(-5, 0, 0));
    } else {
        int W, H;
        PC->GetViewportSize(W, H);
        C->SetProjectionMode(ECameraProjectionMode::Orthographic);
        C->bAutoCalculateOrthoPlanes = false;
        C->OrthoNearClipPlane = 10;
        C->OrthoFarClipPlane = 6800;
        C->SetOrthoWidth(Width * FMath::Max(1., H > 0 ? double(W) / H * 9. / 16. : 1.));
        FRotator Rot(-52, 0, 0);
        Camera->SetActorLocationAndRotation(FVector(Pan.Y - 42, Pan.X, 38) - Rot.Vector() * 3360, Rot);
    }
    if (PC->GetViewTarget() != Camera)
        PC->SetViewTarget(Camera);
}
FString FArena::Name(int Id) const {
    if (Id < 0 || Id >= int(State().units.size()))
        return {};
    const auto &F = State().units[Id];
    return Rules.Data().Characters[F.card.face].Callsign;
}
void FArena::Notify(FString Text) {
    Message = Text;
    MessageTime = 3;
}
void FArena::Select(int Id, bool Add) {
    Aim = Book = Inspect = -1;
    if (Id < 0 || Id >= int(State().units.size()) || State().units[Id].hp <= 0) {
        if (!Add)
            Selected.clear();
        return;
    }
    if (State().units[Id].side) {
        Inspect = Id;
        return;
    }
    if (!Add)
        Selected.clear();
    if (nvn::contains(Selected, Id))
        std::erase(Selected, Id);
    else
        Selected.push_back(Id);
}
void FArena::Issue(const nvn::Order &O) {
    if (Selected.empty()) {
        Notify(TEXT("请先选择蓝队角色"));
        return;
    }
    std::vector<nvn::Plan> Plans;
    auto Points = nvn::formation(State(), Selected, O.pos);
    for (int Id : Selected) {
        if ((O.action == "cast" && Id != Owner()) || (O.action == "follow" && Id == O.target))
            continue;
        auto P = O;
        if (P.action == "move" || P.action == "advance")
            P.pos = Points.at(Id);
        Plans.push_back({Id, {P}});
    }
    if (Plans.empty())
        return;
    auto Why = Sim.submit(Plans);
    if (!Why.empty()) {
        Notify(UTF8_TO_TCHAR(Why.c_str()));
        return;
    }
    if (Checking)
        Journal +=
            FString::Printf(TEXT("order %llu %llu %d %s %d %d %.6f %.6f\n"), State().match, State().step,
                            Owner(), UTF8_TO_TCHAR(O.action.c_str()), O.target, O.skill, O.pos.x, O.pos.y);
    Aim = Book = Inspect = -1;
    Notify(State().paused ? TEXT("已下令   ·   空格继续") : TEXT("已下令"));
}
void FArena::Skill(int K) {
    if (Owner() < 0 || K < 0)
        return;
    const auto &F = State().units[Owner()];
    if (!F.available(K)) {
        Notify(TEXT("技能冷却中或次数已耗尽"));
        return;
    }
    Book = -1;
    if (nvn::spell(K).aim == nvn::Self)
        Issue({"cast", F.pos, -1, K});
    else {
        Aim = K;
        Notify(Caption(K) + TEXT("   ·   左键指定目标，右键取消"));
    }
}
void FArena::Tick(float Dt) {
    if (Finished)
        return;
    if (Expedition) {
        Expedition->Tick(Dt);
        return;
    }
    if (Benchmark && !Benchmark->Begin(*this))
        return;
    if (WaitingForEffects || !PendingCompile.IsEmpty())
        WarmNextEffect();
    ++Frames;
    if (!Focus && Frames >= 3) {
        FocusArena(*this);
        Focus = true;
    }
    if (MessageTime > 0)
        MessageTime -= Dt;
    if (Model->bEntered && !Playing)
        Enter();
    if (!Playing)
        Preview();
    else {
        if (Round != State().round)
            ResetRound();
        const auto Before = State().elapsed;
        if (!State().paused && (State().winner < 0 || Sim.autoNext)) {
            Clock.add(Checking ? (Phase == 6 ? 15 : 1) * nvn::Dt : double(Dt));
            while ((!Benchmark || State().step < FArenaBenchmark::Steps) && Clock.consume()) {
                for (const auto &F : State().units)
                    Previous[F.id] = F.pos;
                const double Start = Benchmark ? FPlatformTime::Seconds() : 0;
                Sim.tick();
                if (Benchmark)
                    Benchmark->Step(Start);
                for (const auto &E : Sim.drain())
                    Process(E);
                if (Round != State().round) {
                    ResetRound();
                    break;
                }
                if (State().winner != -1 && !Sim.autoNext) {
                    Clock.reset();
                    break;
                }
            }
        }
        std::erase_if(Selected, [&](int Id) { return !State().units[Id].hp; });
        if (Selected.empty())
            Aim = Book = -1;
        // Let the final death clip settle without taking another simulation step.
        double Delta = FMath::Max(0., State().elapsed - Before);
        if (State().winner != -1 && !State().paused && Delta == 0 && Outro < 2.5) {
            Delta = FMath::Min(2.5 - Outro, double(Dt));
            Outro += Delta;
        }
        Sync(Delta, State().winner != -1 ? 1.f : Clock.alpha());
    }
    UpdateCamera();
    if (Benchmark)
        Benchmark->End(*this);
    if (Checking)
        Test();
}
