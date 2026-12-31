#include "Arena.h"
#include "NvNPlayback.h"
#include "UnrealClient.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

void FArena::Shot(const FString &Tag) {
    if (NoFX)
        return;
    auto Path = FPaths::ConvertRelativePathToFull(FPaths::ProjectSavedDir() / TEXT("Tests") / (Tag + TEXT(".png")));
    FScreenshotRequest::RequestScreenshot(Path, true, false);
}
void FArena::Require(bool Ok, const FString &What) {
    if (Ok || Finished)
        return;
    UE_LOG(LogTemp, Error, TEXT("I1: check failed %s phase %d frame %d step %llu %s %s"), *What, Phase, Frames,
           State().step, *Message, *Model->Notice);
    Finished = true;
    FPlatformMisc::RequestExitWithStatus(false, 1);
}
void FArena::Test() {
    if (Frames == 1) IFileManager::Get().MakeDirectory(*(FPaths::ProjectSavedDir() / TEXT("Tests")), true);
    const auto &S = State();
    if (Frames > 1600) {
        Require(false, TEXT("timeout"));
        return;
    }
    auto Ready = [&]() {
        if (Bodies.IsEmpty())
            return false;
        for (auto &B : Bodies)
            if (!B.Player || !B.Actor)
                return false;
        return true;
    };
    switch (Phase) {
    case 0:
        if (Frames == 32) {
            Require(Ready(), TEXT("preview"));
            auto Invalid = Model->Teams;
            if (Invalid[0][0].Skills.IsEmpty()) {
                Require(false, TEXT("missing career skills"));
                return;
            }
            Invalid[0][0].Skills[0] = nvn::Fireball;
            nvn::Teams Rejected;
            Require(!Convert(Invalid, Rejected), TEXT("reject skill substitution"));
            Shot(TEXT("01-draft"));
        }
        if (Frames == 36) {
            Model->Choose(TEXT("count:-1"));
            Model->Choose(TEXT("count:-1"));
            Model->Choose(TEXT("face:4"));
            Model->Choose(TEXT("play"));
            Require(Model->bEntered, TEXT("draft save"));
            Phase = 1;
        }
        break;
    case 1:
        if (Frames < 45)
            break;
        if (!Playing || !Ready() || S.size != 1 || !S.paused) {
            Require(false, TEXT("1v1 deployment"));
            break;
        }
        Shot(TEXT("02-duel"));
        TestInput(*this, 1);
        Require(S.units[0].order.action == "attack", TEXT("target"));
        TestInput(*this, 2);
        Phase = 2;
        break;
    case 2:
        if (S.step == 3) {
            TestInput(*this, 3);
            Require(Aim == nvn::Magic, TEXT("magic prepared"));
            TestInput(*this, 4);
        }
        if (S.step == 32) {
            if (S.shots.size() != 3 || Releases != 1 || (!NoFX && Flights.Num() != 3)) {
                Require(false, TEXT("three missiles"));
                break;
            }
            TestInput(*this, 2);
            Frozen = S.shots[0].pos;
            Seconds = Bodies[0].Player->Seconds;
            FreezeStep = S.step;
            Shot(TEXT("03-flight"));
            Phase = 3;
        }
        break;
    case 3:
        Require(S.step == FreezeStep && S.shots.size() == 3 && Frozen.dist(S.shots[0].pos) == 0 &&
                    Bodies[0].Player->Seconds == Seconds && Hits == 0,
                TEXT("freeze"));
        if (Frames == 81) {
            TestInput(*this, 5);
            Require(S.units[0].order.action == "move", TEXT("replace order while paused"));
            Shot(TEXT("04-paused"));
        }
        if (Frames >= 88) {
            TestInput(*this, 2);
            Phase = 4;
        }
        break;
    case 4:
        if (S.step >= 33 && S.step <= 35)
            Shot(FString::Printf(TEXT("05-resume-%llu"), S.step));
        if (Arrivals == 3) {
            Require(Hits == 3 && S.shots.empty() && LastHP - S.units[0].hp - S.units[1].hp == Damage &&
                        Damage > 0 && S.units[0].pos.y > 0,
                    TEXT("single application"));
            UE_LOG(LogTemp, Display,
                   TEXT("I1: step %llu frozen until resume, releases %d arrivals %d hits %d hp loss %d"),
                   FreezeStep, Releases, Arrivals, Hits, Damage);
            Shot(TEXT("06-impact"));
            Phase = 5;
        }
        break;
    case 5:
        if (S.step > 96) {
            Sim.autoBlue = true;
            Phase = 6;
        }
        break;
    case 6:
        if (S.winner >= 0) {
            Require(S.scores[0] + S.scores[1] == 1, TEXT("result"));
            UE_LOG(LogTemp, Display, TEXT("I1: winner %d step %llu"), S.winner, S.step);
            Phase = 7;
        }
        break;
    case 7:
        if (Outro < .65)
            break;
        if (Outro < .9) {
            if (FreezeStep != 0) {
                Shot(TEXT("07-result"));
                FreezeStep = 0;
            }
            break;
        }
        Sim.newRound();
        ResetRound();
        Require(S.round == 2 && S.paused && S.step == 0 && Impacts.IsEmpty() && Flights.IsEmpty() &&
                    Numbers.IsEmpty() && S.shots.empty(),
                TEXT("round reset"));
        Phase = 8;
        break;
    case 8:
        Return();
        Model->Reset();
        Model->Choose(TEXT("load"));
        Require(Model->Teams[0].Num() == 1 && Model->Teams[0][0].Face == 4, TEXT("roster roundtrip"));
        Phase = 9;
        break;
    case 9:
        Require(!Playing && Ready(), TEXT("return draft"));
        Model->Reset();
        Model->Choose(TEXT("play"));
        Phase = 10;
        break;
    case 10:
        if (!Playing || S.size != 3 || !Ready()) {
            Require(false, TEXT("3v3"));
            break;
        }
        Select(1);
        Chat(TEXT("group"));
        Require(Groups.Num() > 0, TEXT("tactics"));
        Skill(nvn::Fireball);
        Require(Aim == nvn::Fireball, TEXT("fireball equipped"));
        Issue({"cast", {280, 0}, -1, nvn::Fireball});
        Select(2);
        Issue({"cast", S.units[3].pos, 3, nvn::Net});
        Message.Empty();
        Phase = 11;
        break;
    case 11:
        TestInput(*this, 6);
        Require(Owner() == 1, TEXT("portrait picks mage"));
        Shot(TEXT("08-squad"));
        Phase = 14;
        break;
    case 14:
        TestInput(*this, 7);
        Require(Book == -2, TEXT("matrix button"));
        Shot(TEXT("08-matrix"));
        Phase = 15;
        break;
    case 15:
        TestInput(*this, 8);
        Require(Book == -2 && Aim == -1 && S.units[1].order.skill == nvn::Fireball,
                TEXT("unprepared spell is disabled"));
        Book = -1;
        TestInput(*this, 9);
        Require(!S.paused, TEXT("start orb"));
        Phase = 12;
        break;
    case 12:
        if (S.step == 6)
            Shot(TEXT("09-ignition"));
        if (S.step == 12)
            Shot(TEXT("09-burst"));
        if (S.step == 24)
            Shot(TEXT("09-flame"));
        if (S.step == 48) {
            Require(S.units[3].hp == 98 && S.units[4].hp == 54 && S.units[5].hp == 71, TEXT("fireball damage"));
            Require(Hits >= 3 && (NoFX ? Impacts.IsEmpty() : Impacts.Num() >= 2), TEXT("fireball"));
            Shot(TEXT("09-fireball"));
            UE_LOG(LogTemp, Display, TEXT("I1: 3v3 step %llu hp %d/%d/%d effects %d"), S.step, S.units[3].hp,
                   S.units[4].hp, S.units[5].hp, Impacts.Num());
        }
        if (S.step == 82) {
            Require(S.units[3].has(nvn::Net), TEXT("net control"));
            ShowLog = true;
            Shot(TEXT("10-log"));
        }
        if (S.step == 90) {
            Return();
            Model->Reset();
            Model->Teams = Rules.Defaults(2);
            Model->Teams[0][0] = Rules.CareerMember(12);
            Model->Teams[0][1].Book[3] = 2; // prepare Quicken instead of Fireball
            Enter();
            Require(Playing && S.size == 2, TEXT("support deployment"));
            if (Finished) return;
            Width = 1040;
            Pan = {-120, 125};
            Select(1);
            Issue({"cast", S.units[0].pos, 0, nvn::Quicken});
            Sim.pause(false);
            Phase = 16;
        }
        break;
    case 16:
        if (S.step == 15) {
            Require(S.units[0].has(nvn::Quicken), TEXT("haste on ally"));
            Shot(TEXT("11-haste"));
            Select(0);
            Issue({"move", {200, 160}});
        }
        if (S.step == 33)
            Shot(TEXT("12-haste-run"));
        if (S.step == 50) {
            Require(Bodies[0].SpeedTrail.IsValid() == !NoFX, TEXT("haste movement trail"));
            Shot(TEXT("12-haste-moving"));
            Phase = 17;
        }
        break;
    case 17:
        if (S.units[0].hp > 0 && S.units[0].hp < S.units[0].maxHp) {
            LastHP = S.units[0].hp;
            Pan = {S.units[0].pos.x, S.units[0].pos.y};
            Select(0);
            Issue({"cast", S.units[0].pos, 0, nvn::LayHands});
            Phase = 18;
        }
        Require(S.step < 220 && S.units[0].hp > 0, TEXT("wounded paladin"));
        break;
    case 18:
        if (!S.units[0].available(nvn::LayHands)) {
            Require(S.units[0].hp > LastHP && !Bodies[0].SpeedTrail.IsValid(), TEXT("healed and stopped"));
            FreezeStep = S.step;
            Phase = 19;
        }
        Require(S.step < 270, TEXT("lay hands cast"));
        break;
    case 19:
        if (S.step == FreezeStep + 20)
            Shot(TEXT("13-lay-hands"));
        if (S.step == FreezeStep + 40)
            Shot(TEXT("14-healing-aura"));
        if (S.step >= FreezeStep + 48) {
            Return();
            Model->Reset();
            Phase = 13;
        }
        break;
    case 13: {
        for (int N : {2, 4, 5, 6, 7, 8}) {
            Model->Teams = Rules.Defaults(N);
            if (N == 8)
                for (int Id = 0; Id < 16; Id++)
                    Model->Teams[Id / 8][Id % 8] = Rules.CareerMember(Id);
            Enter();
            Require(Playing && Ready() && Bodies.Num() == 2 * N, TEXT("deployment and all faces"));
            if (Finished)
                return;
            Return();
        }
        UE_LOG(LogTemp, Display, TEXT("I1: deployment 1..8 and all 16 faces"));
        auto Path = FPaths::ConvertRelativePathToFull(
            FPaths::ProjectSavedDir() / (NoFX ? TEXT("Tests/nofx-events.txt") : TEXT("Tests/commands-events.txt")));
        Require(
            FFileHelper::SaveStringToFile(Journal, *Path, FFileHelper::EEncodingOptions::ForceUTF8WithoutBOM),
            TEXT("event trace"));
        if (!Finished) {
            UE_LOG(LogTemp, Display, TEXT("I1: PASS draft duel freeze hit reset save load 3v3 haste lay hands"));
            Finished = true;
            FPlatformMisc::RequestExitWithStatus(false, 0);
        }
    } break;
    }
}
