#include "Expedition.h"
#include "Async/Async.h"
#include "HAL/FileManager.h"
#include "Misc/Crc.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Serialization/MemoryReader.h"
#include "Serialization/MemoryWriter.h"

namespace {
constexpr uint32 MarchMagic = 0x4E564E31; // NVN1, landing zone on Lvl_FirstPerson
constexpr uint32 MarchVersion = 2;
constexpr int MaxBytes = 512 * 1024;

bool InBounds(const FVector &P) {
    return !P.ContainsNaN() && P.X >= 16500 && P.X <= 38500 && P.Y >= -2500 && P.Y <= 19500 &&
           FMath::Abs(P.Z) < 50000;
}

// Validate counts before allocating, including on files with a valid checksum.
template <typename T>
bool Array(FArchive &Ar, TArray<T> &Items, int Limit) {
    int32 Count = Items.Num();
    Ar << Count;
    if (Ar.IsError() || Count < 0 || Count > Limit)
        return false;
    if (Ar.IsLoading())
        Items.SetNum(Count);
    for (auto &Value : Items)
        Ar << Value;
    return !Ar.IsError();
}

bool CardData(FArchive &Ar, FNvnCard &Card) {
    Ar << Card.Face << Card.Level << Card.Branch << Card.Race << Card.Prey << Card.Agent;
    if (!Array(Ar, Card.Scores, 6) || !Array(Ar, Card.Skills, 64) ||
        !Array(Ar, Card.Feats, 3) || !Array(Ar, Card.Book, 4))
        return false;
    TArray<FString> Keys;
    if (Ar.IsSaving()) {
        Card.Equipment.GetKeys(Keys);
        Keys.Sort();
    }
    if (!Array(Ar, Keys, 16))
        return false;
    for (const FString &Key : Keys) {
        if (Key.IsEmpty() || Key.Len() > 64 || (Ar.IsLoading() && Card.Equipment.Contains(Key)))
            return false;
        FString &Value = Card.Equipment.FindOrAdd(Key);
        Ar << Value;
        if (Ar.IsError() || Value.Len() > 128)
            return false;
    }
    return true;
}

bool Transfer(FArchive &Ar, FMarchState &S, uint64 &Sequence) {
    uint32 Magic = MarchMagic, Version = MarchVersion;
    Ar << Magic << Version << Sequence;
    if (Ar.IsError() || Magic != MarchMagic || Version < 1 || Version > MarchVersion || !Sequence || Sequence == MAX_uint64)
        return false;
    Ar << S.Campaign << S.Step << S.Carry << S.Paused << S.Center << S.Yaw << S.Zoom << S.Follow;
    if (Ar.IsError() || !S.Campaign.IsValid() || S.Step > (1ULL << 60) ||
        !FMath::IsFinite(S.Carry) || S.Carry < 0 || !InBounds(S.Center) || !FMath::IsFinite(S.Yaw) ||
        !FMath::IsFinite(S.Zoom) || S.Zoom < 720 || S.Zoom > 3800)
        return false;
    if (Ar.IsLoading())
        S.Party.SetNum(4);
    if (S.Party.Num() != 4)
        return false;
    TMap<FGuid, int> Indices;
    for (int I = 0; I < S.Party.Num(); ++I) {
        auto &W = S.Party[I];
        Ar << W.Id << W.Role << W.Position << W.Yaw << W.Order << W.Arrival << W.Next << W.Striding;
        if (Version >= 2)
            Ar << W.WaitSteps;
        if (W.WaitSteps < 0 || W.WaitSteps > 180)
            return false;
        if (!W.Id.IsValid() || Indices.Contains(W.Id) || !InBounds(W.Position) || !FMath::IsFinite(W.Yaw) ||
            !CardData(Ar, W.Card) || !Array(Ar, W.Path, 4096) || W.Next < 0 || W.Next > W.Path.Num() ||
            (W.Striding && !W.Moving()))
            return false;
        for (int J = 0; J < W.Path.Num(); ++J)
            if (!InBounds(W.Path[J]) || W.Path[J].Z < 810 ||
                (J && FVector::Dist2D(W.Path[J - 1], W.Path[J]) > 142))
                return false;
        if (W.Moving() && FVector::Dist2D(W.Path[W.Next], W.Position) > 220)
            return false;
        Indices.Add(W.Id, I);
    }
    // Persist identity, never indices into a particular run's Party array.
    TArray<FGuid> Selected;
    if (Ar.IsSaving())
        for (int I : S.Selection) {
            if (!S.Party.IsValidIndex(I))
                return false;
            Selected.Add(S.Party[I].Id);
        }
    if (!Array(Ar, Selected, 4))
        return false;
    if (Ar.IsLoading()) {
        for (const auto &Id : Selected) {
            const int *Index = Indices.Find(Id);
            if (!Index || S.Selection.Contains(*Index))
                return false;
            S.Selection.Add(*Index);
        }
    }
    return !Ar.IsError();
}

bool ReadGeneration(const FString &File, FMarchState &State, uint64 &Sequence) {
    const int64 Length = IFileManager::Get().FileSize(*File);
    if (Length < 32 || Length > MaxBytes)
        return false;
    TArray<uint8> Bytes;
    if (!FFileHelper::LoadFileToArray(Bytes, *File) || Bytes.Num() != Length)
        return false;
    uint32 Stored;
    const int32 Size = Bytes.Num() - sizeof(Stored);
    FMemory::Memcpy(&Stored, Bytes.GetData() + Size, sizeof(Stored));
    if (FCrc::MemCrc32(Bytes.GetData(), Size) != Stored)
        return false;
    struct FSlotReader final : FMemoryReader {
        explicit FSlotReader(const TArray<uint8> &Input) : FMemoryReader(Input) { ArMaxSerializeSize = 1024; }
    } Reader(Bytes);
    Reader.SetLimitSize(Size);
    return Transfer(Reader, State, Sequence) && Reader.Tell() == Size;
}

// Alternate two complete generations. Never touch the latest valid copy during a commit.
struct FGeneration {
    FString File;
    FMarchState State;
    uint64 Sequence = 0;
    bool Valid = false;
    explicit FGeneration(const FString &Path) : File(Path) {
        Valid = ReadGeneration(File, State, Sequence);
    }
};

bool Commit(const FString &Base, FMarchState &Snapshot) {
    auto &Files = IFileManager::Get();
    if (!Files.MakeDirectory(*FPaths::GetPath(Base), true))
        return false;
    FGeneration A(Base + TEXT(".a")), B(Base + TEXT(".b"));
    const bool KeepA = A.Valid && (!B.Valid || A.Sequence >= B.Sequence);
    const FString &Target = KeepA ? B.File : A.File;
    uint64 Sequence = 1 + (KeepA ? A.Sequence : B.Valid ? B.Sequence : 0);
    TArray<uint8> Bytes;
    FMemoryWriter Writer(Bytes);
    if (!Transfer(Writer, Snapshot, Sequence) || Bytes.Num() > MaxBytes - 4)
        return false;
    uint32 Check = FCrc::MemCrc32(Bytes.GetData(), Bytes.Num());
    Writer << Check;
    const FString Temp = Target + TEXT(".tmp");
    if (!FFileHelper::SaveArrayToFile(Bytes, *Temp))
        return false;
    FGeneration Verified(Temp);
    if (!Verified.Valid || Verified.Sequence != Sequence || !Files.Move(*Target, *Temp, true, false, false, true))
        return false;
    UE_LOG(LogTemp, Display, TEXT("March saved %s sequence %llu step %llu"), *Target, Sequence, Snapshot.Step);
    return true;
}

bool SameBuild(const FWalker &A, const FWalker &B) {
    const auto &X = A.Card;
    const auto &Y = B.Card;
    return A.Role == B.Role && X.Face == Y.Face && X.Level == Y.Level && X.Branch == Y.Branch &&
           X.Race == Y.Race && X.Prey == Y.Prey && X.Agent == Y.Agent && X.Scores == Y.Scores &&
           X.Feats == Y.Feats && X.Skills == Y.Skills && X.Book == Y.Book &&
           X.Equipment.OrderIndependentCompareEqual(Y.Equipment);
}
} // namespace

FString FExpedition::SlotPath() const {
    const FString Root = Testing ? TEXT("Tests/Worlds/S1") : TEXT("Worlds/Northwatch");
    return FPaths::ProjectSavedDir() / Root / FString::Printf(TEXT("slot%d"), Slot);
}

void FExpedition::RefreshSlot() {
    FGeneration A(SlotPath() + TEXT(".a")), B(SlotPath() + TEXT(".b"));
    if (A.Valid || B.Valid) {
        const auto &Latest = A.Valid && (!B.Valid || A.Sequence > B.Sequence) ? A : B;
        SlotStatus = Latest.State.TimeLabel(true);
    } else {
        SlotStatus = IFileManager::Get().FileExists(*A.File) || IFileManager::Get().FileExists(*B.File)
                         ? TEXT("不可用") : TEXT("空档");
    }
}

void FExpedition::CycleSlot() {
    if (!Ready || PendingSave.IsValid())
        return;
    Slot = 1 + Slot % 3;
    RefreshSlot();
    Notify(FString::Printf(TEXT("档位 %d   F5 保存   F9 读取"), Slot));
}

void FExpedition::SaveWorld() {
    if (!Ready || Inactive)
        return;
    if (PendingSave.IsValid()) {
        Notify(TEXT("正在保存，请稍候"));
        return;
    }
    // Input and complete simulation steps both run on the game thread.
    SavedTime = TimeLabel(true);
    SlotStatus = TEXT("保存中");
    PendingSave = Async(EAsyncExecution::ThreadPool,
        [Path = SlotPath(), Snapshot = FMarchState(*this)]() mutable { return Commit(Path, Snapshot); });
}

void FExpedition::FinishSave(bool Wait) {
    if (!PendingSave.IsValid() || (!Wait && !PendingSave.IsReady()))
        return;
    const bool Ok = PendingSave.Get();
    PendingSave = TFuture<bool>();
    SlotStatus = Ok ? SavedTime : FString(TEXT("写入失败"));
    Notify(Ok ? FString::Printf(TEXT("已保存到档位 %d   %s"), Slot, *SavedTime)
              : FString(TEXT("保存失败，请检查磁盘空间与权限")));
    if (!Ok)
        UE_LOG(LogTemp, Warning, TEXT("March save failed: %s"), *SlotPath());
}

bool FExpedition::Restore(FMarchState &&State) {
    // S1 only supports the four fixed loadouts. Rebind existing views by build, even if the
    // saved party was reordered. Never partially apply a rejected snapshot.
    TArray<FBodyView> Views;
    TSet<int> Used;
    for (const auto &W : State.Party) {
        const int Index = Party.IndexOfByPredicate([&](const FWalker &Live) { return SameBuild(W, Live); });
        FVector Grounded = W.Position;
        if (!Game.Bodies.IsValidIndex(Index) || Used.Contains(Index) || !Ground(Grounded) ||
            FMath::Abs(Grounded.Z - W.Position.Z) > 120.)
            return false;
        Used.Add(Index);
        Views.Add(Game.Bodies[Index]);
    }
    static_cast<FMarchState &>(*this) = MoveTemp(State);
    Game.Bodies = MoveTemp(Views);
    SkipDelta = true;
    Present(0);
    Camera(0);
    return true;
}

bool FExpedition::LoadWorld() {
    if (!Ready || Inactive)
        return false;
    if (PendingSave.IsValid()) {
        Notify(TEXT("保存完成后才能读取"));
        return false;
    }
    FGeneration A(SlotPath() + TEXT(".a")), B(SlotPath() + TEXT(".b"));
    if (B.Valid && (!A.Valid || B.Sequence > A.Sequence))
        Swap(A, B);
    bool Backup = !B.Valid && IFileManager::Get().FileExists(*B.File);
    FGeneration *Loaded = nullptr;
    if (A.Valid && Restore(MoveTemp(A.State)))
        Loaded = &A;
    else if (B.Valid && Restore(MoveTemp(B.State))) {
        Loaded = &B;
        Backup = true;
    }
    if (!Loaded) {
        SlotStatus = TEXT("未读入");
        Notify(TEXT("没有可用存档，保留当前远征"));
        return false;
    }
    SlotStatus = TimeLabel(true);
    Notify(FString::Printf(TEXT("%s   %s"), Backup ? TEXT("备份载入") : TEXT("已读取"), *TimeLabel()));
    UE_LOG(LogTemp, Display, TEXT("March loaded %s sequence %llu step %llu campaign %s"),
           *Loaded->File, Loaded->Sequence, Step, *Campaign.ToString());
    return true;
}

// W11. The first process continues uninterrupted to camp. The second starts at the beach,
// loads the mid-route snapshot and must reproduce each walker's exact arrival step.
bool FExpedition::CheckPersistence() {
    FinishSave(true);
    auto Matches = [&](const FMarchState &Expected) {
        if (Step != Expected.Step || Campaign != Expected.Campaign || Paused != Expected.Paused ||
            Carry != Expected.Carry || Selection != Expected.Selection || Party.Num() != Expected.Party.Num())
            return false;
        for (int I = 0; I < Party.Num(); ++I) {
            const auto &A = Party[I];
            const auto &B = Expected.Party[I];
            if (A.Id != B.Id || !SameBuild(A, B) || A.Position != B.Position || A.Yaw != B.Yaw ||
                A.Path != B.Path || A.Next != B.Next || A.Order != B.Order || A.Arrival != B.Arrival ||
                !A.Arrival || A.Striding != B.Striding || A.WaitSteps != B.WaitSteps)
                return false;
        }
        return true;
    };
    TestKey(EKeys::F6); // slot 2, reference state
    if (ResumeTest) {
        const FMarchState Resumed = *this;
        if (!LoadWorld() || !Matches(Resumed))
            return false;
        UE_LOG(LogTemp, Display, TEXT("S1: W11 restart matched step %llu; arrivals %llu %llu %llu %llu"),
               Step, Party[0].Arrival, Party[1].Arrival, Party[2].Arrival, Party[3].Arrival);
        return true;
    }
    if (Slot != 2)
        return false;
    const FMarchState Reference = *this;
    SaveWorld();
    FinishSave(true);
    if (!LoadWorld() || !Matches(Reference))
        return false;

    CycleSlot(); // slot 3 is disposable and under Saved/Tests only
    Paused = true;
    Select(1, false);
    const auto SelectedId = Party[1].Id;
    Party.Swap(0, 1);
    Game.Bodies.Swap(0, 1);
    Selection = {0};
    SaveWorld();
    FinishSave(true);
    const FMarchState Reordered = *this;
    Paused = false;
    SaveWorld();
    FinishSave(true);
    FGeneration A(SlotPath() + TEXT(".a")), B(SlotPath() + TEXT(".b"));
    if (!A.Valid || !B.Valid)
        return false;
    if (A.Sequence < B.Sequence)
        Swap(A, B);
    if (A.State.Paused || !B.State.Paused)
        return false;
    Party.Swap(0, 1);
    Game.Bodies.Swap(0, 1);
    Selection = {1};
    TArray<uint8> Damaged;
    if (!FFileHelper::LoadFileToArray(Damaged, *A.File))
        return false;
    Damaged[12] ^= 1;
    if (!FFileHelper::SaveArrayToFile(Damaged, *A.File) || !LoadWorld() || !Matches(Reordered) ||
        Party[Selection[0]].Id != SelectedId)
        return false;
    if (!FFileHelper::SaveArrayToFile(TArray<uint8>{1, 2, 3}, *B.File) || LoadWorld() || !Matches(Reordered))
        return false;
    CycleSlot();
    CycleSlot();
    if (!LoadWorld() || !Matches(Reference))
        return false;
    UE_LOG(LogTemp, Display, TEXT("S1: W11 reference step %llu; reorder, backup and invalid slots passed"), Step);
    return true;
}
