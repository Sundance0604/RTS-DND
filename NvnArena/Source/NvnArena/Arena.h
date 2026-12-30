#pragma once
#include "NvnRoster.h"
#include "NvnTactics.h"
#include "CoreMinimal.h"
#include "NvnDraftData.h"
#include "NvnDraftMock.h"
#include "NvnDraftModel.h"

#include "UObject/WeakObjectPtr.h"
class AActor;
class APlayerController;
class SNvnDraftPage;
class SArenaHUD;
class ACameraActor;
class UNvNPlayback;
class UNiagaraComponent;
class SEditableTextBox;
class SOverlay;
using FLineup = TArray<TArray<FNvnCard>>;

struct FBodyView {
    AActor *Actor = nullptr;
    UNvNPlayback *Player = nullptr;
    int Motion = 0, Action = 0;
};
struct FImpact {
    TWeakObjectPtr<UNiagaraComponent> FX;
    double Birth, Life;
    int Follow;
    float Height;
};
struct FFlight {
    TWeakObjectPtr<UNiagaraComponent> FX;
    double Birth;
    int From, To, Skill;
};
struct FNumber {
    int Unit;
    FString Value;
    double Birth;
    bool Heal;
};
struct FArena : INvnDraftStore, INvnPreviewRenderer {
    UWorld *World = nullptr;
    APlayerController *PC = nullptr;
    ACameraActor *Camera = nullptr;
    FNvnSnapshotRules Rules;
    FNvnMockData Mock;
    TUniquePtr<FNvnMockGearCatalog> Gear;
    TUniquePtr<FNvnDraftModel> Model;
    TSharedPtr<SNvnDraftPage> Page;
    TSharedPtr<SArenaHUD> HUD;
    TSharedPtr<SEditableTextBox> Input;
    TSharedPtr<SOverlay> Overlay;
    TSharedPtr<FJsonObject> Wardrobe[2];
    TMap<int, FName> Clips;
    TArray<FBodyView> Bodies;
    TArray<FImpact> Impacts;
    TArray<FFlight> Flights;
    TArray<FNumber> Numbers;
    TArray<nvn::Vec> Previous;
    TMap<int, nvn::Ids> Groups;
    nvn::Ids Selected;
    nvn::Battle Sim;
    FString Data, File, Error, Message, PreviewKey;
    int Inspect = -1, Aim = -1, Book = -1, Phase = 0, Frames = 0, Round = 0;
    int64 NextMatch = 1, LastEvent = 0;
    bool Playing = false, Checking = false, ShowLog = false, Typing = false, Focus = false, Finished = false,
         NoFX = false;
    double Carry = 0, MessageTime = 0, Outro = 0;
    float Width = 1960.f;
    FVector2D Pan = FVector2D::ZeroVector;
    FString Journal;
    nvn::Vec Frozen;
    float Seconds = 0;
    uint64 FreezeStep = 0;
    int Hits = 0, Releases = 0, Arrivals = 0, LastHP = 0, Damage = 0;
    void Init(UWorld *InWorld);
    void Shutdown();
    void Tick(float Dt);
    void Enter();
    void Return();
    void ClearViews();
    void ResetRound();
    void UpdateCamera();
    void Sync(double Elapsed, float Alpha);
    void Process(const nvn::Event &E);
    UNiagaraComponent *Particle(const FString &Path, FVector At);
    void SyncFlights();
    void Effect(const FString &Path, nvn::Vec P, float Height, float Life, int Follow = -1);
    FBodyView Spawn(const FNvnCard &Card);
    void Preview();
    void Notify(FString Text);
    void Chat(const FString &Text);
    void ToggleChat(bool Open);
    void Issue(const nvn::Order &Order);
    void Skill(int Id);
    void Select(int Id, bool Add = false);
    void Test();
    void Shot(const FString &Tag);
    void Require(bool Ok, const FString &What);
    bool Convert(const FLineup &Source, nvn::Teams &Target) const;
    bool Save(const FLineup &Source) override;
    bool Load(FLineup &Target) override;
    // The transparent draft page exposes the live camera and modular character.
    void DrawPreview(FSlateWindowElementList &, const FGeometry &, int32 &, const FVector2D &,
                     const FVector2D &, float, bool, int32, int32, bool) const override {}
    static FVector Point(nvn::Vec P, float Z = 0) { return FVector(P.y, P.x, Z); }
    const nvn::Snapshot &State() const { return Sim.state(); }
    int Owner() const { return Selected.empty() ? -1 : Selected.front(); }
    FString Name(int Id) const;
    FString Caption(int K) const { return UTF8_TO_TCHAR(nvn::spell(K).name); }
};
void TestInput(FArena &Game, int Stage);
void InstallHUD(FArena &Game);
void ShowArena(FArena &Game, bool Show);
void FocusArena(FArena &Game);
