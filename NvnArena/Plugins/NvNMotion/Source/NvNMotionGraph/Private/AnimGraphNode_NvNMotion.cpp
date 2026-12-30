#include "AnimGraphNode_NvNMotion.h"
#include "AnimGraphNode_Root.h"
#include "AnimGraphNode_Slot.h"
#include "Animation/AnimBlueprint.h"
#include "EdGraph/EdGraph.h"
#include "EdGraph/EdGraphSchema.h"
#include "Kismet2/KismetEditorUtilities.h"
#include "Kismet2/BlueprintEditorUtils.h"

bool UNvNGraphTools::InstallNode(UAnimBlueprint* Blueprint)
{
    if(!Blueprint || Blueprint->ParentClass!=UNvNAnimInstance::StaticClass()) return false;
    TArray<UEdGraph*> Graphs;
    Blueprint->GetAllGraphs(Graphs);
    for(UEdGraph* Graph : Graphs)
    {
        TArray<UAnimGraphNode_Root*> Roots;
        Graph->GetNodesOfClass(Roots);
        if(Roots.Num()!=1) continue;
        UEdGraphPin* Result=Roots[0]->FindPin(TEXT("Result"));
        if(!Result) return false;
        if(Result->LinkedTo.IsEmpty())
        {
            FGraphNodeCreator<UAnimGraphNode_NvNMotion> Creator(*Graph);
            auto* Source=Creator.CreateNode();
            Source->NodePosX=Roots[0]->NodePosX-350;
            Source->NodePosY=Roots[0]->NodePosY;
            Creator.Finalize();
            UEdGraphPin* Pose=Source->FindPin(TEXT("Pose"));
            if(!Pose || !Graph->GetSchema()->TryCreateConnection(Pose,Result)) return false;
            FBlueprintEditorUtils::MarkBlueprintAsStructurallyModified(Blueprint);
        }
        if(Result->LinkedTo.Num()!=1) return false;
        UEdGraphPin* Feed=Result->LinkedTo[0];
        if(auto* Motion=Cast<UAnimGraphNode_NvNMotion>(Feed->GetOwningNode()))
        {
            FGraphNodeCreator<UAnimGraphNode_Slot> CreateSlot(*Graph);
            UAnimGraphNode_Slot* Slot=CreateSlot.CreateNode();
            Slot->Node.SlotName=TEXT("DefaultSlot");
            Slot->Node.bAlwaysUpdateSourcePose=true;
            Slot->NodePosX=Roots[0]->NodePosX-330;
            Slot->NodePosY=Roots[0]->NodePosY;
            CreateSlot.Finalize();
            UEdGraphPin* Input=Slot->FindPin(TEXT("Source"));
            UEdGraphPin* Output=Slot->FindPin(TEXT("Pose"));
            if(!Input || !Output) return false;
            Motion->NodePosX=Slot->NodePosX-320;
            Graph->GetSchema()->BreakSinglePinLink(Feed,Result);
            if(!Graph->GetSchema()->TryCreateConnection(Feed,Input) ||
               !Graph->GetSchema()->TryCreateConnection(Output,Result)) return false;
            FBlueprintEditorUtils::MarkBlueprintAsStructurallyModified(Blueprint);
        }
        else if(!Cast<UAnimGraphNode_Slot>(Feed->GetOwningNode())) return false;
        FKismetEditorUtilities::CompileBlueprint(Blueprint);
        return Blueprint->Status!=BS_Error;
    }
    return false;
}
