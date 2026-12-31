#pragma once
#include "Arena.h"
#include "Async/Future.h"
#include "InputCoreTypes.h"

struct FWalker {
    FGuid Id;
    int Role = 0;
    FNvnCard Card;
    FVector Position = FVector::ZeroVector;
    double Yaw = 180;
    uint64 Order = 0, Arrival = 0;
    TArray<FVector> Path;
    int Next = 0;
    int WaitSteps = 0;
    bool Striding = false;
    bool Moving() const { return Next < Path.Num(); }
    void Stop() {
        Path.Reset();
        Next = 0;
        WaitSteps = 0;
        Striding = false;
        Arrival = 0;
        ++Order;
    }
};

// One day = 15 unpaused minutes. Only completed 60 Hz steps advance the calendar.
struct FMarchClock {
    static constexpr uint64 StepsPerDay = 15 * 60 * 60;
    uint64 Step = 0;
    double Carry = 0;
    bool Paused = false;
    int Accumulate(double Seconds);
    FString TimeLabel(bool Compact = false) const;
};

// Value-only snapshot. Coordinates are native UE centimetres. No UObjects cross the save boundary.
struct FMarchState : FMarchClock {
    FGuid Campaign;
    TArray<FWalker> Party;
    TArray<int> Selection;
    FVector Center{36200, 6200, 910};
    double Yaw = 102, Zoom = 1940;
    bool Follow = true;
};

struct FExpedition : FMarchState {
    explicit FExpedition(FArena &InGame) : Game(InGame) {}
    FArena &Game;
    bool Testing = false, Inactive = false;
    int Slot = 1;
    FString SlotStatus;
    FString Message;
    double MessageTime = 0;
    void Init();
    void Shutdown();
    void SaveWorld();
    bool LoadWorld();
    void CycleSlot();
    void TogglePause();
    void Tick(float Dt);
    void Select(int Index, bool Add);
    bool Issue(FVector Goal);
    bool Click(FVector2D Pixel);
    void MoveCamera(double Forward, double Right);
    void Notify(const FString &Text);
    void InstallPanel();

  private:
    friend struct FMarchAudit;
    void RunMarchAudit();
    TMap<FIntPoint, double> GroundCache;
    TSet<FIntPoint> Blocked;
    int Frame = 0, Stage = 0;
    bool Ready = false;
    bool ResumeTest = false, SkipDelta = false;
    FDelegateHandle Activation;
    FVector LastTravel[4]{};
    void OnFocus(bool Active);
    TFuture<bool> PendingSave;
    FString SavedTime;
    FString SlotPath() const;
    void RefreshSlot();
    void TestKey(const FKey &Key);
    void FinishSave(bool Wait);
    bool Restore(FMarchState &&State);
    bool CheckPersistence();
    bool CheckClock();
    bool CheckFacing() const;
    bool Ground(FVector &P) const;
    void IndexObstacles();
    double Height(FIntPoint Key);
    bool Route(FVector Start, FIntPoint Goal, TArray<FVector> &Path,
               const TSet<FIntPoint> &Occupied, int SearchLimit = 4096);
    bool CanAdvance(FWalker &Walker);
    bool Spawn();
    void Advance();
    void Present(double Dt);
    void Camera(double Dt);
    void Check();
    bool CheckControls(FVector2D GoalPixel);
    void Fail(const TCHAR *What);
};
