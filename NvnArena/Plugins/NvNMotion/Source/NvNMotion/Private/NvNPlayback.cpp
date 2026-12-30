#include "NvNPlayback.h"
#include "Components/SkeletalMeshComponent.h"
#include "Engine/SkeletalMesh.h"
#include "Animation/Skeleton.h"
#include "Animation/AnimClassInterface.h"
#include "Engine/World.h"
#include "Animation/AnimationPoseData.h"
#include "TwoBoneIK.h"

namespace
{
struct FExit { FName From; FName Run; float At; FName Idle; };
const FExit Exits[] = {
    {TEXT("Attack1"),TEXT("Attack1_to_Run_1"),.73f,TEXT("Attack1_To_Idle")},
    {TEXT("Attack2"),TEXT("Attack2_to_Run_1"),.90f,TEXT("Attack2_To_Idle")},
    {TEXT("Spell3"),TEXT("Spell3_To_Run"),.75f,TEXT("Spell3_To_Idle")},
    {TEXT("Spell4_Dash1"),TEXT("Spell4_Dash1_to_run"),.60f,TEXT("Spell4_Dash1_to_idle")},
    {TEXT("Spell1_0"),NAME_None,0,TEXT("Spell1_To_Idle")}
};
}

FName UNvNPlayback::RunName() const
{
    return Library && Library->RoleId==5 ? TEXT("Run_Base1") : TEXT("Run");
}

bool UNvNPlayback::Start(UNvNMotionSet* Set,FName Name,float Fade,float Phase)
{
    UAnimSequence* Asset=Set ? Set->Find(Name) : nullptr;
    if (!Asset || Asset->GetPlayLength()<=0 || !FMath::IsFinite(Phase) || !FMath::IsFinite(Fade))
    {
        Failure=FString::Printf(TEXT("Invalid motion %s"),*Name.ToString());
        return false;
    }
    const bool CanBlend=Library && Library->BodyId==Set->BodyId && Phase==0;
    Library=Set;
    Clip=Name;
    Duration=Asset->GetPlayLength();
    Seconds=FMath::Clamp(Phase,0.f,1.f)*Duration;
    BlendSeconds=CanBlend ? FMath::Clamp(Fade,0.f,Duration*.5f) : 0;
    ++Serial;
    Failure.Reset();
    return true;
}

bool UNvNPlayback::PlayClip(UNvNMotionSet* Set,FName Name,float Fade,float Phase)
{
    if (!Start(Set,Name,Fade,Phase)) return false;
    Pending.Reset();
    Follow=NAME_None;
    Running=true;
    return true;
}

void UNvNPlayback::SetRunning(bool Enabled) { Running=Enabled; }

void UNvNPlayback::Scrub(float TimeSeconds)
{
    if(!FMath::IsFinite(TimeSeconds)) return;
    Seconds=FMath::Clamp(TimeSeconds,0.f,Duration);
    BlendSeconds=0;
    Pending.Reset();
    Follow=NAME_None;
    Running=false;
}

void UNvNPlayback::PlayChain()
{
    if (!PlayClip(Library,TEXT("Idle1"))) return;
    Pending={RunName(),TEXT("Attack1"),TEXT("Attack2"),
        Library->RoleId==5 ? FName(TEXT("Spell1_0")) : FName(TEXT("Spell1")),TEXT("Idle1")};
}

void UNvNPlayback::Advance(float DeltaSeconds)
{
    float Left=DeltaSeconds*PlayRate;
    if(!Library || !Running || !FMath::IsFinite(Left) || Left<=0) return;
    // A stalled editor tick can cross an exit, the authored transition and the next clip.
    while(Left>0 && Running)
    {
        const FName Run=RunName(),Idle=TEXT("Idle1");
        const bool Leaving=!Follow.IsNone();
        FName Target=Leaving ? Follow : (Pending.IsEmpty() ? NAME_None : Pending[0]);
        if(Target.IsNone() && Clip!=TEXT("Death"))
        {
            if(EndMode==TEXT("run")) Target=Run;
            if(EndMode==TEXT("idle")) Target=Idle;
        }
        float End=Duration;
        if(!Pending.IsEmpty() && (Clip==Run || Clip==Idle)) End=FMath::Min(1.1f,End);
        FName Bridge;
        if(Leaving) End=FMath::Max(.033f,End-.14f);
        else if(Library->RoleId==5)
        {
            for(const FExit& Exit:Exits)
            {
                if(Clip!=Exit.From) continue;
                if(Target==Run && Seconds<=Exit.At+.11f && Library->Find(Exit.Run))
                {
                    Bridge=Exit.Run;
                    End=FMath::Min(End,Exit.At);
                }
                else if(Target==Idle && Library->Find(Exit.Idle))
                {
                    Bridge=Exit.Idle;
                    End=FMath::Max(0.f,End-.05f);
                }
            }
        }
        End=FMath::Max(End,Seconds);
        const float Needed=End-Seconds;
        const bool Reached=Left>=Needed;
        const float Before=Seconds;
        Seconds=Reached ? End : Seconds+Left;
        Left=Reached ? Left-Needed : 0.f;
        if(const float* Mark=Library->AttackMarkers.Find(Clip); Mark && Before<*Mark && Seconds>=*Mark)
        {
            ++ContactCount;
            const uint32 OldSerial=Serial;
            AttackContact.Broadcast(Clip,*Mark);
            if(Serial!=OldSerial || !Running) return;
        }
        if(!Reached) return;
        if(Target.IsNone() && EndMode!=TEXT("loop"))
        {
            Running=false;
            Seconds=Duration;
            return;
        }
        if(Target.IsNone() || (Target==Clip && !Leaving && Pending.IsEmpty()))
        {
            const FString Key=Clip.ToString();
            const bool Repeat=Key.StartsWith(TEXT("Attack")) || Key.StartsWith(TEXT("Spell")) ||
                              Clip==TEXT("Crit");
            if(!Start(Library,Clip,Repeat ? .10f : 0.f)) { Running=false; return; }
            if(!Library->AttackMarkers.Contains(Clip)) Left=FMath::Fmod(Left,Duration);
            continue;
        }
        if(!Leaving && !Pending.IsEmpty()) Pending.RemoveAt(0);
        Follow=Bridge.IsNone() ? NAME_None : Target;
        const float Fade=Bridge.IsNone() ? (Target==Run ? .13f : Target==Idle ? .18f : .095f)
                                         : (Target==Run ? .033f : .08f);
        if(!Start(Library,Bridge.IsNone()?Target:Bridge,Fade)) Running=false;
    }
}

FString UAnimNotify_NvNCue::GetNotifyName_Implementation() const
{
    return SkillId==INDEX_NONE ? EventName.ToString() :
        FString::Printf(TEXT("%s  #%d"),*EventName.ToString(),SkillId);
}

void UAnimNotify_NvNCue::Notify(USkeletalMeshComponent* MeshComp,UAnimSequenceBase* Animation,const FAnimNotifyEventReference& Reference)
{
    if(auto* Instance=MeshComp ? Cast<UNvNAnimInstance>(MeshComp->GetAnimInstance()) : nullptr)
        Instance->OnCue.Broadcast(EventName,Action,SkillId);
    Super::Notify(MeshComp,Animation,Reference);
}

float UNvNAnimInstance::PlayAction(UNvNMotionSet* Set,FName Action,float Rate)
{
    UAnimMontage* Montage=Set ? Set->Actions.FindRef(Action).Get() : nullptr;
    return Montage && FMath::IsFinite(Rate) && Rate>0 ? Montage_Play(Montage,Rate) : 0.f;
}

float UNvNAnimInstance::PlaySkill(UNvNMotionSet* Set,int32 SkillId,float Rate)
{
    UAnimMontage* Montage=Set ? Set->Skills.FindRef(SkillId).Get() : nullptr;
    return Montage && FMath::IsFinite(Rate) && Rate>0 ? Montage_Play(Montage,Rate) : 0.f;
}

UNvNPlayback* UNvNAnimInstance::CreatePlayer()
{
    Player=NewObject<UNvNPlayback>(this);
    return Player;
}

void UNvNAnimInstance::NativeUpdateAnimation(float DeltaSeconds)
{
    Super::NativeUpdateAnimation(DeltaSeconds);
    if(Player && GetWorld() && GetWorld()->IsGameWorld() && !IsAnyMontagePlaying()) Player->Advance(DeltaSeconds);
}

bool UNvNPlayback::Present(USkeletalMeshComponent* Body,TSubclassOf<UAnimInstance> AnimClass,
                           USkeletalMeshComponent* Head,USkeletalMeshComponent* Hair)
{
    const UAnimSequence* Asset=Library ? Library->Find(Clip) : nullptr;
    const auto* Interface=AnimClass ? IAnimClassInterface::GetFromClass(AnimClass.Get()) : nullptr;
    if(!Body || !AnimClass || !AnimClass->IsChildOf(UNvNAnimInstance::StaticClass()) || !Asset ||
       !Body->GetSkeletalMeshAsset() || !Interface || Interface->GetTargetSkeleton()!=Asset->GetSkeleton() ||
       !Asset->GetSkeleton()->IsCompatibleMesh(Body->GetSkeletalMeshAsset()))
    {
        Failure=TEXT("Animation class, clip or body skeleton mismatch");
        return false;
    }
    if(!Body->GetAnimInstance() || Body->GetAnimInstance()->GetClass()!=AnimClass.Get())
        Body->SetAnimInstanceClass(AnimClass);
    UNvNAnimInstance* Instance=Cast<UNvNAnimInstance>(Body->GetAnimInstance());
    if(!Instance) { Failure=TEXT("Failed to initialize NvN animation instance"); return false; }
    Instance->Player=this;
    for(USkeletalMeshComponent* Part : {Head,Hair})
        if(Part && Part->LeaderPoseComponent.Get()!=Body) Part->SetLeaderPoseComponent(Body);
#if WITH_EDITOR
    if(Body->GetWorld() && !Body->GetWorld()->IsGameWorld())
    {
        Body->SetUpdateAnimationInEditor(true);
        Body->TickAnimation(0.f,false);
        Body->RefreshBoneTransforms();
        Body->UpdateComponentToWorld();
        Body->MarkRenderDynamicDataDirty();
    }
#endif
    return true;
}

void FAnimNode_NvNMotion::Initialize_AnyThread(const FAnimationInitializeContext& Context)
{
    FAnimNode_Base::Initialize_AnyThread(Context);
    Displayed.Reset();
    Previous.Reset();
    LastStamp=0;
}

void FAnimNode_NvNMotion::PreUpdate(const UAnimInstance* Instance)
{
    const auto* NvN=Cast<UNvNAnimInstance>(Instance);
    const UNvNPlayback* P=NvN ? NvN->Player.Get() : nullptr;
    Sequence=P && P->Library ? P->Library->Find(P->Clip) : nullptr;
    if(!Sequence) return;
    Stamp=P->Serial;
    Time=P->Seconds;
    Alpha=P->Blending() ? FMath::SmoothStep(0.f,P->BlendSeconds,Time) : 1.f;
    TwoHanded=P->EnableGrip && P->MainHand==TEXT("DWA_II") && P->OffHand.IsNone()
        && P->Library->RoleId==0 && (P->Clip==TEXT("Crit") || P->Clip==TEXT("Spell4")
            || P->Clip==TEXT("Spell1Windup_Upper"));
}

namespace
{
// The folded fingers straddle the shaft. Work in component space, not at
// the skeletal origin, and preserve the authored slide along the local Z axis.
void FitSupportHand(FCompactPose& Pose,float Weight)
{
    const FBoneContainer& Bones=Pose.GetBoneContainer();
    auto Find=[&](FName Name)
    {
        const int32 Id=Bones.GetPoseBoneIndexForBoneName(Name);
        return Id==INDEX_NONE ? FCompactPoseBoneIndex(INDEX_NONE) : Bones.MakeCompactPoseIndex(FMeshPoseBoneIndex(Id));
    };
    auto World=[&](FCompactPoseBoneIndex Id)
    {
        FTransform Result=Pose[Id];
        for(auto Parent=Pose.GetParentBoneIndex(Id);Parent.IsValid();Parent=Pose.GetParentBoneIndex(Parent))
            Result*=Pose[Parent];
        return Result;
    };
    const auto Grip=Find(TEXT("AxeGrip")), Arm=Find(TEXT("Shoulder_L")), Elbow=Find(TEXT("Elbow_L")), Hand=Find(TEXT("Wrist_L"));
    if(!Grip.IsValid() || !Arm.IsValid() || !Elbow.IsValid() || !Hand.IsValid()) return;
    if(Pose.GetParentBoneIndex(Hand)!=Elbow || Pose.GetParentBoneIndex(Elbow)!=Arm) return;
    FVector Palm[2]={FVector::ZeroVector,FVector::ZeroVector};
    static const FName Tips[2][8]={
        {TEXT("IndexFinger1_R"),TEXT("IndexFinger4_R_endBone"),TEXT("MiddleFinger1_R"),TEXT("MiddleFinger4_R_endBone"),
         TEXT("RingFinger1_R"),TEXT("RingFinger4_R_endBone"),TEXT("PinkyFinger1_R"),TEXT("PinkyFinger4_R_endBone")},
        {TEXT("IndexFinger1_L"),TEXT("IndexFinger4_L_endBone"),TEXT("MiddleFinger1_L"),TEXT("MiddleFinger4_L_endBone"),
         TEXT("RingFinger1_L"),TEXT("RingFinger4_L_endBone"),TEXT("PinkyFinger1_L"),TEXT("PinkyFinger4_L_endBone")}
    };
    const FTransform Shaft=World(Grip);
    for(int32 Side=0; Side<2; ++Side)
    {
        for(FName Name:Tips[Side])
        {
            const auto Finger=Find(Name);
            if(!Finger.IsValid()) return;
            Palm[Side]+=World(Finger).GetTranslation()*.125;
        }
        Palm[Side]=Shaft.InverseTransformPosition(Palm[Side]);
    }
    const FVector Axis(-.33,.02,0);
    FVector Shift=Palm[0]-Axis;
    Shift.Z=0;
    FVector Target=Axis+(Shift*.65).GetClampedToMaxSize(1.8);
    Target.Z=Palm[1].Z;
    const FVector Move=Shaft.TransformVectorNoScale(Target-Palm[1]);
    // Ignore distant authored gestures and avoid snapping during a hand-off.
    if(Move.SizeSquared()>=100. || Move.IsNearlyZero() || FMath::Abs(Target.Z)>=55.) return;
    Weight*=float((1.-FMath::SmoothStep(4.,10.,Move.Size())) *
                  (1.-FMath::SmoothStep(40.,55.,FMath::Abs(Target.Z))));
    FTransform A=World(Arm),B=World(Elbow),C=World(Hand);
    FVector Goal=C.GetLocation()+Move.GetClampedToMaxSize(3.)*Weight;
    const FVector PalmOffset=Shaft.TransformPosition(Palm[1])-C.GetLocation();
    // Reach the grip line without lengthening either arm segment. Sliding
    // along the shaft costs less than pushing a straight elbow past its limit.
    const FVector Axial=Shaft.GetUnitAxis(EAxis::Z);
    const double Reach=FVector::Dist(A.GetLocation(),B.GetLocation())+FVector::Dist(B.GetLocation(),C.GetLocation());
    const FVector Span=Goal-A.GetLocation();
    const double Along=Span.Dot(Axial);
    const double Limit=FMath::Sqrt(FMath::Max(0.,Reach*Reach-Span.SizeSquared()+Along*Along));
    Goal+=Axial*FMath::Clamp(FMath::Clamp(Along,-Limit,Limit)-Along,-3.*Weight,3.*Weight);
    const FVector Pole=B.GetLocation();
    AnimationCore::SolveTwoBoneIK(A,B,C,Pole,Goal,false,1.,1.);
    // Absorb the residual at the wrist with at most 14 degrees of twist.
    FVector Error=Goal-C.GetLocation();
    Error-=Axial*Error.Dot(Axial);
    if(!Error.IsNearlyZero() && PalmOffset.SizeSquared()>1.)
    {
        const FQuat Turn=FQuat::FindBetweenVectors(PalmOffset,PalmOffset+Error);
        const double Fraction=FMath::Min(1.,FMath::DegreesToRadians(14.)*Weight/FMath::Max(1.e-6,Turn.GetAngle()));
        C.SetRotation((FQuat::Slerp(FQuat::Identity,Turn,Fraction)*C.GetRotation()).GetNormalized());
    }
    Pose[Arm]=A.GetRelativeTransform(World(Pose.GetParentBoneIndex(Arm)));
    Pose[Elbow]=B.GetRelativeTransform(A);
    Pose[Hand]=C.GetRelativeTransform(B);
}
}

void FAnimNode_NvNMotion::Evaluate_AnyThread(FPoseContext& Output)
{
    if(!Sequence) { Output.ResetToRefPose(); return; }
    FAnimationPoseData Data(Output);
    const FAnimExtractContext Context(double(Time),false);
#if WITH_EDITOR
    // Inspect the authored 60/120 Hz keys even when platform compression resamples at 30 Hz.
    Sequence->GetBonePose(Data,Context,true);
#else
    Sequence->GetAnimationPose(Data,Context);
#endif
    auto& Pose=Output.Pose;
    if(LastStamp!=Stamp)
    {
        Previous=Displayed;
        LastStamp=Stamp;
    }
    const bool Mix=Alpha<1 && Previous.Num()==Pose.GetNumBones();
    Displayed.SetNumUninitialized(Pose.GetNumBones());
    for(FCompactPoseBoneIndex Index : Pose.ForEachBoneIndex())
    {
        if(Mix)
        {
            FTransform Target=Pose[Index];
            Pose[Index].Blend(Previous[Index.GetInt()],Target,Alpha);
        }
    }
    if(TwoHanded && Alpha>0) FitSupportHand(Pose,Alpha);
    for(FCompactPoseBoneIndex Index : Pose.ForEachBoneIndex())
    {
        Displayed[Index.GetInt()]=Pose[Index];
    }
}
