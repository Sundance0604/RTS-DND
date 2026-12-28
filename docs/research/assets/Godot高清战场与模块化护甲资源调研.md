# RTS-DND｜Godot 风格化战场美术资源与画质可行性调研

2026-12-25 · 适用范围为桌面版 Godot 4.7.2 .NET、Forward+、当前 NvN 遭遇战。目标参照《英雄联盟》PC 端**正常对局的俯视镜头**，不包括宣传片、原画、皮肤展示或角色特写。

## 结论与选择

**保留 Godot，值得做一张高清样板战场。** 对于同屏 6–16 人、镜头距离可控、场地较小的项目，我判断现有渲染和战斗架构能支撑接近参照的地表层次、角色辨识度与技能反馈。现成素材能够搭出完整的免费原型。要让所有职业在走动、转身、前摇、命中和多人混战中都显得统一，还要专门处理角色剪影、贴图配色、动作时点和特效层次。现阶段没有证据保证整套画质或帧率已经达标。

**先做同一个人体的换甲验证，再用一名战士、一名法师、一名盗贼和一块草地验证画面。** 将同一组模型分成红蓝两队，先打通顺势斩、冰风暴、魔法飞弹、捕获网和治疗术。这五项能暴露近战边界、范围落点、弹道、控制状态和友方反馈的大部分风险。用相同镜头和战斗输入做旧版与新版对比，再决定是否扩展至 12 个头像。

| 决策 | 首选 | 选择依据 |
|---|---|---|
| 最快看到统一的 3v3 | KayKit Adventurers Free 2.0 + Character Animations Free 1.1 | 同作者角色、武器和动作，适合先量出接入成本。造型较可爱、表面较简洁 |
| 更接近长期目标 | Quaternius Universal Base Characters + Fantasy Outfits + Universal Animation Library | 可分别处理身材、服装、队色与武器。先做一个穿甲角色，与 KayKit 在相同机位对照 |
| 地表与植被 | Voxel Core Lab 草地与泥土 + Quaternius Ultimate Stylized Nature | 手绘底色控制对比度，场边靠树冠、岩石和阴影建立空间层次 |
| 技能 | SquigglyFish 免费 Standard 样包 + Binbun 魔法与命中效果 | 可从 Godot 4 场景、粒子和着色器开始，集中处理暂停、寿命、色彩和技能半径 |
| 扩展边界 | 首版沿用平地，保留模拟中的坐标与命中逻辑 | 暂时无需更换引擎、引入大地图地形插件或改写寻路 |

**证据范围**　核对了作者发布页、许可说明、Godot 文档、当前代码和既有本机渲染日志。下文的“可直接复用”指作者提供可获取的文件和明确的复用许可，且有具体的工程接入途径。未下载解包这些候选素材，也未做新素材的视觉对比或性能实测。数量、版本和压缩包大小以调研时的页面为准。点击资源名可查看作者预览和下载入口。

## 1. 基础人体与可换护甲

**第一项实验用同一个人穿两套装备。** 优先验证 Quaternius 的基础人体与奇幻装备能否共享骨架、交换部件并维持动画。KayKit 留作固定外形的低成本对照。若只允许做一次试验，先做穿甲战士，避免把后续 12 套服装绑在互不兼容的模型上。

### 本机《龙之信条 2》检查结果

在本机 Steam 库找到游戏本体和独立角色编辑器。检查了文件名、扩展名、大小及相关 Mod 压缩包的目录，没有解包游戏 PAK、执行 Mod、读取角色存档或转出模型。下表中的数字包含本机装过的补丁和 Mod，仅代表本机情况。

| 检查位置 | 实际发现 | 能否直接给 Godot 穿甲 |
|---|---|---|
| Steam 的 `common/Dragons Dogma 2` | 本体 Build 26256634。目录递归统计 19 个 .pak，合计约 89.37 GiB。另有 `ItemArmorData.user.3`、`ExItemArmorData.user.3` 和头发相关 .pfb.18 文件 | 未找到散装 GLB、glTF、FBX、OBJ、Blend，也未见散装 .mesh、.tex、.mdf2 等目标文件。装备数据表和预制引用不足以提供人体网格与蒙皮 |
| Steam 的 `common/Dragons Dogma 2 Character Creator & Storage` | 2 个 .pak，合计约 5.83 GiB。未找到上述独立模型文件 | [官方产品页](https://store.steampowered.com/app/2674810/Dragons_Dogma_2_Character_Creator__Storage/)说明角色数据可以传给游戏本体。未查到面向 Godot 的通用骨架或模型导出功能 |
| 本地 `DARGON` 的 Mod 下载目录 | 检查了 15 个 ZIP 和目录内可列出的 RAR、7z。FirstPersonBody 提供脚本和说明，角色预设包可见 JSON，No Job Requirements 包可见装备数据，Extended Character Editor 还有两个嵌套 PAK | 这些压缩包的可见目录里没有找到可直用的独立人形或护甲网格。嵌套 PAK 内部未核实，不能推断其中具体内容 |

**判定分两层。** 技术上，当前工程的模型加载器不读取这些 PAK 或角色参数，现有目录没有现成的可穿戴套件。许可上，[Capcom 的 Steam 版协议](https://store.steampowered.com/eula/2054970_eula_0)第 1.1、6.2、8.1(i) 条涉及私人游玩、权利保留和复制修改等限制。没有查到可以把原作人体、护甲和纹理移入独立游戏或随 GitHub 分发的许可。免费发行也没有补充这项授权。建议把游戏留作观察护甲分区、体型变化、披风与武器穿插的参照。Mod 作者自己制作且另有开放许可的原始模型可单独评估。

### 能实际用于换装验证的候选

| 候选 | 可以先做什么 | 关键核查 |
|---|---|---|
| **[Quaternius 基础人体](https://quaternius.itch.io/universal-base-characters) + [奇幻模块服装](https://quaternius.itch.io/modular-character-outfits-fantasy)** | 首选。两者有免费 Standard 下载。作者注明人形骨架、匹配的 Size 体型形变以及兼容动作库。如有独立部件，先选一套胸甲和一件下装做蒙皮测试 | [完整产品规格](https://quaternius.com/packs/modularcharacteroutfitsfantasy.html)把全部 12 套、62 个部件与 Blender 源文件列入完整档。**未确认免费包内有哪几件独立护甲。** 先核对 Standard 中独立部件、整套服装和绑定姿势。若只有整套，可先换整身，并独立替换头盔或武器 |
| [Stuffin3D 骑士甲与中世纪武器](https://stuffin3dcom.itch.io/free-knight-armor-medieval-weapons-3d) | CC0，22 个带 PBR 材质的 GLB，含全身板甲和武器。可用来验证武器比例、金属材质和硬质附件 | 发布页没有保证护甲已分件并适配前一行的骨架。整套甲若为静态网格，需拆件、适配身形、绑定和降面 |
| [Luana Coppio 全身甲骑士](https://magicalgothgirrl.itch.io/fullplate-armor-knight) | CC0，提供 Blend、FBX、GLB 和简单绑定，便于查看低模板甲关节 | 有意采用复古低分辨率风格。可验证头盔拆装和关节，长期材质需重做 |
| [MakeHuman / MPFB 核心素材](https://static.makehumancommunity.org/about/license.html) | 官方说明核心资产为 CC0。如果后期需要很多种体型，可作为可调人体备选 | 软件源代码另有许可，第三方衣物逐件核查。换底模后必须重新验证整套甲、权重与动作 |

**现成的 Godot 参考工程**　[kirbycope/godot-quaternius](https://github.com/kirbycope/godot-quaternius)整理了底模、动画和换装的导入笔记。[装备导入记录](https://github.com/kirbycope/godot-quaternius/blob/main/assets/modular_character_outfits/_README.md)使用 Source 包，并报告特定骑士肩甲、胸甲、头盔、腿甲和靴子的 glTF 导入问题。Quaternius 的[版本记录](https://quaternius.itch.io/modular-character-outfits-fantasy)也列过部分导出修正。因此要用当次拿到的文件实测，不能把第三方记录直接视为当前版本的结果。

### 工程建议

1. **统一骨架。** 首版固定一个人形比例、一套 Skeleton3D、一个动画播放器。把装备挂在同一个角色根节点下。人体和衣服先核对骨名、静止姿势、骨骼绑定矩阵和轴向。动作可以重定向，不代表衣服自动合身。
2. **按变形需求拆分。** 头盔、单侧刚性肩甲、剑、盾等可用 [BoneAttachment3D](https://docs.godotengine.org/en/stable/classes/class_boneattachment3d.html) 跟随指定骨骼。贴身衣、长袍、跨关节胸甲和裤子使用共享骨架的 [MeshInstance3D 与 Skin](https://docs.godotengine.org/en/stable/classes/class_meshinstance3d.html)。腰带和披风按实际变形处理。第一版披风先用骨骼动画。
3. **允许装备遮盖人体。** 保留完整底模作为制作母版，运行时将上臂、胸腹、大腿等分区隐藏。装备记录覆盖区域、占用槽位、冲突项和队色材质。全盔隐藏冲突发型，长袍可同时占用胸腿两槽。若服装自带身体部分，关闭重复人体，防止双层皮肤。
4. **先在战前换装。** 每件物品拆开保存外观标识与规则标识。试验阶段更换板甲不改 AC、移速、职业、技能和碰撞体，队色也独立于金属材质。现有变巨术会放大角色根模型，武器和护甲必须一起缩放，脚圈仍按战斗规则显示。
5. **试穿验收。** 同一人物按“基础内衬 → 胸甲、头盔和盾 → 换回内衬”的顺序操作。检查举盾、挥剑、跑步急转、双手施法、倒地及变巨。近景查肩、腋、髋、膝穿插，默认镜头查形体差异，暂停时换镜头检查挂点。通过后再增加第二体型、法袍与盗贼轻甲。

## 2. 怎样判断是否接近目标

[Riot 对《英雄联盟》战斗清晰度的说明](https://www.leagueoflegends.com/en-us/news/dev/clarity-in-league/)强调角色的轮廓识别、信息的重要性排序，以及视觉边界和实际判定的对应关系。结合本项目，建议将“画质”拆成四项独立验收。

| 对局中能看到什么 | 现有工程能利用什么 | 仍需制作的部分 | 判断 |
|---|---|---|---|
| 战士、法师、盗贼一眼可辨 | 每人已有独立模型、朝向、脚圈与头像 | 战士用宽肩和盾，法师用长杖和长袍，盗贼用低重心和双刃。红蓝布料占据相同位置 | 三个职业可行。12 个独立英雄的辨识度还需逐人设计 |
| 草地、道路、林缘有纵深 | 正交相机、方向光阴影、平面和边界装饰已存在 | 手绘色块、地面明暗、树冠分组、接触阴影和遮挡处理 | 最适合第一轮验证 |
| 命中前看得懂，命中后看得清 | 已有施法前摇、技能圆、弹道和战斗时钟 | 起手姿势、预警、释放、命中、消散分开处理，持续状态单独计时 | 素材充足，时序接入是主要工作 |
| 8v8 仍能操作 | 已有头像点选、简化血条和战术暂停 | 同类增益叠加降亮度，降低背景细节和透明层重叠 | 需压力测试。精美的单个特效不代表 16 人混战清晰 |

一个实用的尺度估算来自[坐标换算](../../../godot_warcraft3/apps/game/packages/map/data/wc3_coords.gd)与[相机](../../../godot_warcraft3/apps/game/encounter/arena.gd)。默认正交视野高度为 14.2。按 1080 像素高、相机偏移量 (0, 26, 22)、模型直立高度 1.8 个世界单位估算，脚到头的投影约为 **88 像素**，720p 下约为 **59 像素**，武器和身体前后厚度另计。角色的肩甲外缘、武器朝向和披风大色块比脸部微小细节更值得优先投入。这是几何估算，实际模型应在近、中、远三档取图测量。

## 3. 可复用资源清单

接入工作按当前工程划分。**轻**表示可从 Godot 场景、网格或贴图开始做少量配置。**中**表示要调整着色器、动画映射或特效播放方式。**重**表示涉及骨骼装配、模块化换装或地形系统。标为轻的资源也要完成导入和许可核验。

### 3.1 角色、武器和动画

| 作者与资源 | 可先取用的版本和文件 | 使用方式与限制 | 工作量 |
|---|---|---|---|
| Kay Lousberg · [KayKit Adventurers](https://kaylousberg.itch.io/kaykit-adventurers) | CC0，Free 2.0，12 MB，FBX / glTF。5 个绑定角色、基础动作、25 件以上武器和配件 | 用剑盾、法杖、短刃配置三种职业。共用渐变图集，若要换队色，先隔离布料区域，避免整个人变色。EXTRA 另计 | 中 |
| Kay Lousberg · [Character Animations](https://kaylousberg.itch.io/kaykit-character-animations) | CC0，Free 1.1，14 MB，FBX / glTF。作者列出 150 多个动作，含单手、双手、双持、防御、远程与施法 | 与上行配套。先选待机、跑步、普攻、施法、死亡。免费版足够做验证，Blender 源文件另售。避开旧版无腿角色的 Legacy 动作包 | 中 |
| Quaternius · [Universal Base Characters](https://quaternius.itch.io/universal-base-characters) | CC0，Standard，122 MB。[作者规格](https://quaternius.com/packs/universalbasecharacters.html)列出人形骨架、可调发型和肤色，整套平均约 1.3 万三角面 | 作为长期角色底模。先测一套身材，穿衣后另算面数、材质数量和蒙皮开销 | 中 |
| Quaternius · [Modular Character Outfits – Fantasy](https://quaternius.itch.io/modular-character-outfits-fantasy) | CC0，Standard，256 MB。作者列出 12 套服装、62 个部件及配色变化，Source 另售 | 配合上行装配。检查肩甲和披风穿插、手腕接缝、身体遮蔽、武器挂点。保留分件，仅合并始终一起更换的网格 | 重 |
| Quaternius · [LowPoly Medieval Weapons](https://quaternius.itch.io/lowpoly-medieval-weapons) | CC0，22 件，FBX / OBJ / Blend | 适合补剑盾、锤、斧等近战轮廓。转换为 GLB，统一握把原点及武器方向 | 轻 |
| Quaternius · [Universal Animation Library](https://quaternius.itch.io/universal-animation-library) 与 [第二辑](https://quaternius.itch.io/universal-animation-library-2) | CC0，先取 Standard，分别为 15 MB、17 MB。第一辑侧重移动和通用动作，第二辑有拆分的连击及收招 | 若提供原地版，优先取用。每次普攻只播放与本次判定匹配的一击。整套宣传的 120+ 和 130+ 动作不能直接当作免费包内的已核实条数 | 中 |

**两条角色路线择一成套使用。** Quaternius 底模、服装和首辑动画 Standard 三包约 393 MB。若优先测固定职业的完整战斗，可取 KayKit 两包，页面标注合计约 26 MB。不要把两套不同比例的角色直接混成一队。它们都适合起步，最终主角的武器造型、招牌动作和手绘明暗仍需定制。

### 3.2 地形、植被与环境道具

| 作者与资源 | 文件与许可 | 本项目的用法 | 工作量 |
|---|---|---|---|
| Voxel Core Lab · [Watercolor Terrain Textures](https://voxelcorelab.itch.io/watercolor-terrain-textures) | CC0，28 MB，16 张可平铺 1024² PNG，草、泥、石、水各四张 | 先取草和泥各一张，弱化笔触对比，用大块色差画出小路、磨损与林缘。只有颜色贴图也可先验收构图 | 中 |
| Poly Haven · [Grass Path 2](https://polyhaven.com/a/grass_path_2)、[Stony Dirt Path](https://polyhaven.com/a/stony_dirt_path) | [CC0](https://polyhaven.com/license)，提供漫反射、法线、粗糙度和高度等贴图 | 写实备选。先看 1K 或 2K 版本，把石砾细节压低，取低频明暗或遮罩。战场中心避免强反光和密集碎石 | 中 |
| Quaternius · [Ultimate Stylized Nature Pack](https://quaternius.com/packs/ultimatestylizednature.html) | CC0，60 多个自然资产，含可平铺纹理和法线，支持 glTF、FBX、OBJ、Blend | 第一轮首选。挑两三种树冠、两种岩石和低矮植物，按疏密成组放置，打破等距一圈的观感 | 轻 |
| Quaternius · [Stylized Nature MegaKit](https://quaternius.itch.io/stylized-nature-megakit) | CC0，Standard 99 MB。[完整套件](https://quaternius.com/packs/stylizednaturemegakit.html)列出 116 个模型 | 第二套环境方案。先看 Standard 的树、岩、草是否够用。作者把风动草、树叶着色器和预配 Godot 工程列为 Source 功能 | 轻至中 |
| Quaternius · [Fantasy Props MegaKit](https://quaternius.itch.io/fantasy-props-megakit) | CC0，Standard 143 MB，含 glTF。整套含武器和中世纪道具 | 用少量木箱、器物营造营地或遗迹边界。可通行区域内避免放置看似阻路却能穿过的道具 | 轻 |
| TokisanGames · [Terrain3D](https://github.com/TokisanGames/Terrain3D) | MIT，Godot 4 地形插件。[版本与二进制包](https://github.com/TokisanGames/Terrain3D/releases)需按目标引擎核对 | 以后需要高差、地形笔刷或大地图时再评估。当前拾取与战斗均假设平地，单独抬高网格会造成脚底、落点和技能圈错位 | 重 |

**推荐的首张地图**为林间训练场。中央保留低对比的草地和一条被踩出的弧形土路，场外用石块、树丛和两段破碎空隙做方向标志。镜头支持旋转，应从四个方位检查树冠遮挡。原有边界细圈和鼠标落点继续保留。

### 3.3 角色与植被着色器

| 资源与作者 | 许可及内容 | 具体接法与局限 | 工作量 |
|---|---|---|---|
| [Flexible Toon Shader](https://godotshaders.com/shader/flexible-toon-shader-godot-4/) · atzuk4451 移植 | MIT，Godot 4，明暗色带、高光、边缘光 | 首测角色材质。低强度边缘光突出肩甲，保留布料队色。先在一个角色上与标准材质对照 | 中 |
| [Complete Cel Shader](https://godotshaders.com/shader/complete-cel-shader-for-godot-4/) · eldskald | MIT，支持描边、法线、环境遮蔽和背光 | 作为前者的备选。只对选中者或遮挡角色测试细描边，远景关闭过粗轮廓 | 中 |
| [Stylized Multimesh Grass Shader](https://godotshaders.com/shader/stylized-multimesh-grass-shader/) · Malido | CC0，风动、颜色、单个位置交互 | 需另备草网格和噪声。先做场边风动，多人交互不能只传一个玩家位置。按区域拆分 [MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html)，避免全场同时绘制 | 中 |
| [Stylized Fluffy Tree Leaves](https://godotshaders.com/shader/stylized-fluffy-tree-leaves/) · Miu | CC0，Godot 4，公告板树叶、风动、边缘光 | 用自有或 CC0 叶片材质和相匹配的叶簇网格。从斜俯视和旋转镜头检查树冠厚度、阴影及闪烁 | 中 |

[Godot Shaders 的许可说明](https://godotshaders.com/license/)区分了代码和预览素材。以上许可只按各帖子中代码块的标注记录，示例截图、模型、贴图和外链仓库须另核。选择一种角色着色器即可。草叶、树叶先用原材质，在地表配色确定后再加风动。

### 3.4 Godot 原生技能特效

以下每一项均有作者标为 **CC0** 的免费下载版本。先取样包中明确列出的效果。挂接时以现有战斗事件为准，关闭特效自带的伤害、移动或重复音效。

| 来源与下载入口 | 免费内容 | 对应项目用途 | 工作量 |
|---|---|---|---|
| SquigglyFish · [Elemental Spells Sampler](https://squigglyfish.itch.io/godot-elemental-spells-vfx-sfx-sampler) | Godot 4.4+，六个 Standard 效果及音效，含 Ice Impact、Ice Spikes。作者列有 4.7.2 测试 | 冰风暴落点。先试单处命中，再在同一范围内分布少量冰刺。检查自动销毁和声音叠加 | 轻至中 |
| SquigglyFish · [Poison, Holy & Shadow Sampler](https://squigglyfish.itch.io/godot-poison-holy-shadow-spells-vfx-sfx-sampler) | 六个效果，含 Poison Cast、Holy Aura、Shadow Impact、Shadow Rift | 毒镖起手、祝福、治疗和闪烁。光环的启动和停止须跟随状态 | 中 |
| SquigglyFish · [Hit & Impact Sampler](https://squigglyfish.itch.io/godot-hit-impact-vfx-sfx-sampler) | 六个效果，含 Ground Slam、Claw Swipe、Shield Block、Parry Flash | 强力斩、近战反馈和攻击弧形参考。D20 未中时避免播放命中火花 | 轻至中 |
| Binbun · [Magic Projectiles VFX](https://binbun3d.itch.io/magic-projectiles-vfx) | 取 MagicProjectilesVFX.zip，包含基础、波浪和标枪型弹体及材质 | 魔法飞弹绑定三条独立弹道，毒镖采用短尾标枪。先关闭自带飞行，复用模拟位置 | 中 |
| Binbun · [Elemental Magic FX](https://binbun3d.itch.io/elemental-magic-fx) | Godot 4.x，免费版提供弹体、起手和区域预设及可调脚本、着色器 | 治疗、回气和施法蓄力。区域效果的大小和颜色可在检查器中调整 | 中 |
| Binbun · [Hit FX](https://binbun3d.itch.io/hit-fx) | 免费版六个命中预设及脚本、着色器 | 近战命中、重击、毒伤小反馈。与上面的 Hit & Impact 二选一，减少材质风格差异 | 轻至中 |
| Godot · [3D 粒子拖尾](https://docs.godotengine.org/en/stable/tutorials/3d/particles/trails.html) | 引擎内置 RibbonTrailMesh 等能力，无需单独下载资源包 | 适合弹体拖尾。顺势斩的完整扇形或圆形范围建议另做可控弧形网格 | 中 |

### 3.5 开源发布时先排除的误选项

| 资源 | 查到的边界 | 本项目处理 |
|---|---|---|
| [Binbun Magic Area VFX](https://binbun3d.itch.io/magic-area-vfx) | 作者明确说明演示版不在其 CC0 授权内 | 不取演示版。改用上表 Elemental Magic FX 的免费区域预设 |
| [JulioVII Stylized Grass & Dirt](https://juliovii.itch.io/ftpgrass-dirt) | 页面写 CC BY，并另提及转售限制。将来计划改为 CC0 | 可作为风格参考。确认具体版本和再分发条款后再决定是否提交源文件 |
| [Pangaman Stylized Ground PBR](https://pangamanstudios.itch.io/stylized-ground-pbr) | 有四款免费样品，作者限制作为素材再分发 | 不纳入默认公开资源目录。先用 Voxel Core Lab 或 Poly Haven |
| [Healing Magic FX Lite](https://thequietstack.itch.io/healing-magic-fx-godot-lite) | 可用于游戏，但作者限制按素材包再分发 | 可作备选。优先用上面的 CC0 光环调整出短促治疗脉冲 |

## 4. 当前 Godot 工程需要改什么

工程本机已有 Godot 4.7.2 .NET、D3D12、Forward+ 与 RTX 5060 Laptop GPU 的渲染记录。[项目配置](../../../godot_warcraft3/apps/game/project.godot)使用 1440×810 的逻辑尺寸，[现有启动器](../../../Play-NvN.cmd)默认打开 1280×720 窗口。以下是从文件核对得出的接入条件。

| 工程入口 | 现状与风险 | 最小改法 |
|---|---|---|
| [skin.gd](../../../godot_warcraft3/apps/game/encounter/skin.gd) 与 [模型缓存](../../../godot_warcraft3/apps/game/packages/map/infra/map_model_cache.gd) | 已能用 RTSDND_ART_INDEX 切换索引。模型分支只认 scn、tscn、glb，实例根应为 Node3D。原样放入 .gltf 会落入其他分支 | 先把资源导入项目的 res:// 路径，使用 GLB 或包装成 TSCN，保存独立索引。文本 glTF 可由 Godot 导入，再从包装场景引用。[官方格式说明](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html) |
| [teams.gd](../../../godot_warcraft3/apps/game/encounter/teams.gd) 与 [draft.gd](../../../godot_warcraft3/apps/game/encounter/draft.gd) | 当前先检查 king、mage、rogue、water 四项，再检查 12 个角色的模型与头像。预览相机还按原角色高度取值。仅提供三个新模型会使选人失败 | 本地对照可从完整旧索引复制一份，仅替换三项。独立公开版应缩小可选名单或补齐 12 个变体，另处理经典模式的水元素依赖。头像从新模型统一机位渲染，名称、缩放同步调整 |
| [actor.gd](../../../godot_warcraft3/apps/game/encounter/actor.gd) 与 [选人预览](../../../godot_warcraft3/apps/game/encounter/draft.gd) | 动作依赖 Stand、Walk、Attack、Spell、Death 等名称，角色只找第一个子 AnimationPlayer。施法前摇期间已有计时，角色动画主要靠释放时的 pose 驱动 | 每套骨架配置动作别名，战前和战中共用。将蓄力动作绑定 preparing，释放动作绑定结算。使用 [BoneMap 和 SkeletonProfileHumanoid](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/retargeting_3d_skeletons.html) 处理跨骨架重定向，禁用根运动位移 |
| [field.gd](../../../godot_warcraft3/apps/game/encounter/field.gd) 与 [ground.gdshader](../../../godot_warcraft3/apps/game/encounter/ground.gdshader) | 80×80 平面，场边循环放 68 个树石实例。地表按 8×4 旧图集采样，粗糙度固定为 1，普通无缝贴图直接替换会取错区域 | 保留边界和坐标。做独立地面材质，平铺草、泥、石，用低频噪声和路径遮罩混合。先换树石并分组，再增加低矮植物。强法线和位移放到最后 |
| [arena.gd](../../../godot_warcraft3/apps/game/encounter/arena.gd) 与 [hud.gd](../../../godot_warcraft3/apps/game/encounter/hud.gd) | 现有魔法飞弹没有单独的 3D 弹体映射，部分显示来自 HUD。多数一次性效果固定 0.85 秒清除，冰风暴还带旧模型的缩放系数 | 为每个效果登记场景、缩放、是否循环、寿命及暂停方法。魔法飞弹接入 flights，保留 HUD 瞄准与状态信息，移除重复装饰。第三方场景自行销毁时同步解除跟踪 |
| [battle.gd](../../../godot_warcraft3/apps/game/encounter/battle.gd) 与 [balance.gd](../../../godot_warcraft3/apps/game/encounter/balance.gd) | 普攻前摇基准 0.27 秒、后摇 0.19 秒，转身可能延后出手。技能另有前摇、命中和持续时间 | 让动作的接触帧匹配实际结算或弹体发射事件。伤害仍由战斗模拟决定。冰风暴半径 260 对应 2.60 世界单位，顺势斩 300 对应 3.00，刀扇 350 对应 3.50 |
| [经典回归测试](../../../godot_warcraft3/apps/game/encounter/tests/check.gd) 与 [构建脚本](../../../godot_warcraft3/Build-Encounter.ps1) | 经典测试校验魔兽队色元数据，默认构建还会提取本机资源。只改角色文件无法证明公开版本能独立启动 | 自备模型把索引中的 wc3_team_colors 设为 false，额外制作队色遮罩。保留经典测试，新包单测阵营辨识与资源完整性，并增加无需本机魔兽目录的构建入口 |

**暂停是最容易漏掉的视觉问题。** 当前暂停冻结 game.elapsed，镜头和聊天仍工作。外部场景的动画、粒子、脚本计时、声音和着色器需要逐项检查。Godot 的 [TIME](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html) 不会随暂停自动冻结。控制圈、施法预警和毒区应读战斗时钟，粒子依靠 [speed_scale](https://docs.godotengine.org/en/stable/classes/class_gpuparticles3d.html) 或等效控制暂停。风吹树叶这类环境动画可以独立继续。特效根节点本身是粒子时，也要处理根节点，现有遍历仅查子节点。

## 5. 15 个技能的素材与自制工作

下表是落地设计。技能名沿用 [balance.gd](../../../godot_warcraft3/apps/game/encounter/balance.gd)。同一个样包可以覆盖几项技能，但仍应给不同规则分配不同的形状和时间提示。

| 职业 | 技能 | 先复用的部分 | 要单独完成的视觉信息 |
|---|---|---|---|
| 战士 | 顺势斩 | Hit & Impact 的挥击亮边或自制拖尾 | 画出实际圆周与外圈奖励区。0.45 秒前摇内跟随移动，释放时再闪光 |
| 战士 | 强力斩 | Hit FX 的短促重击 | 蓄势光附着武器，下一次普攻消耗时熄灭。只有命中才给接触火花 |
| 战士 | 回气 | Holy Aura 缩短并收束 | 身体向内收光，区别于法师从外部施放的治疗术 |
| 战士 | 疾风斩 | 武器拖尾、攻击动画 | 按实战攻击间隔重播，避免假连击和额外伤害提示 |
| 法师 | 祝福术 | Holy Aura | 初次范围提示后只保留弱标记，同目标刷新时不重复叠加光柱 |
| 法师 | 油腻术 | Elemental Magic 的区域几何 | 自制深色油膜。边缘按模拟区域持续 5 秒，避免火焰暗示持续伤害 |
| 法师 | 魔法飞弹 | Magic Projectiles | 三发逐个发射，追踪真实弹体位置，命中或失去目标时停止 |
| 法师 | 冰风暴 | Ice Impact、Ice Spikes | 先画清半径，再表现落冰。当前一次判定，装饰性碎冰不重复显示命中 |
| 法师 | 变巨术 | 现有角色整体缩放与短促环形光 | 验证装备、头顶血条和挂点。结束恢复原比例 |
| 法师 | 人类定身术 | Shadow Impact 或轻量环形效果 | 命中后才显示拘束标记，形状与捕获网区分，持续时间跟随状态 |
| 法师 | 治疗术 | Holy Aura / Elemental Magic | 友方目标先出现上升脉冲，再显示实际回血数字 |
| 盗贼 | 刀扇 | 飞弹包的尖形网格与现有放射线 | 飞刀只说明扇出方向，范围以即时判定为准，未中无受击火花 |
| 盗贼 | 闪烁 | Shadow Rift | 起终点成对出现，终点使用实际避让后的落点，不表现为伤害范围 |
| 盗贼 | 捕获网 | 飞弹载体与现有跟随逻辑 | **需要另做网状网格或交叉绳纹**。命中后附着，禁移动与普攻期间仍应能看清可施法状态 |
| 盗贼 | 毒镖 | Poison Cast、短尾标枪 | 飞行、命中、后续毒伤分开，避免大面积毒云造成范围误读 |

## 6. 上手顺序、验收与发布

### 先做四项验证

| 顺序 | 最小交付内容 | 继续投入的条件 |
|---|---|---|
| 1. 可换甲角色 | 一个基础人体、两种穿着、红蓝配色、完整动作映射 | 角色只由一套骨架驱动。穿脱无重复身体、明显穿插和脚底滑动，攻击时点与旧版一致 |
| 2. 同地图换景 | 草、泥、岩石、两种树冠、一种草簇。保留原场地半径 | 在视野高度 9、14.2、18 和四个方向观察，脚圈、落点、聊天栏、头像及范围预览可辨 |
| 3. 3v3 五技能样板 | 同一场战斗同时出现近战、冰风暴、三发飞弹、捕获网与治疗 | 输入相同命令、种子和队伍，在相同模拟步比较位置、HP、CD、胜负。暂停 5 秒后确认弹体、动作和效果寿命均未提前推进 |
| 4. 8v8 压力场景 | 16 人同屏、多人施法、相机旋转与战术聊天同时开启 | 画质、交互与性能都达标，再扩展到其余技能、装备和头像 |

### 建议的测试标准

- **美术对照**　旧版、只换环境、只换人物、人物环境特效全开，固定同一镜头和场景各存一张 1080p 图和一段 10 秒实战录像。优先问试玩者能否看出正在施法的人、危险区域和被网住的单位。
- **辨识测试**　暂时关掉职业文字，打乱两边站位，随机展示 10 个三秒片段。建议以至少 9 次正确辨识指定角色的职业与阵营为目标。若识别依赖血条上的字，先改剪影、武器比例和阵营色。
- **性能测试**　用真正的 1920×1080 输出，记录渲染比例、抗锯齿和供电模式。各场景预热 20 秒，固定输入跑 60 秒、重复三次，记录 CPU/GPU 帧时、P95/P99、绘制调用、显存和第一次施法卡顿。以 60 FPS 为目标，建议稳定段 P95 帧时不高于 16.7 ms。另记冷启动与首次特效峰值。当前未测得这些结果。
- **降级顺序**　先减少透明粒子重叠、阴影投射植物和远处草簇，再减次要材质细节。保留范围边界、出手时点、队色和负面状态标记。
- **发布测试**　在没有魔兽安装目录和旧缓存的环境运行选人、开战、暂停输入、重开及返回选人。确认 12 个选项都有有效映射，或公开样板仅列出已备齐的选项。检查 [经典测试](../../../godot_warcraft3/apps/game/encounter/tests/check.gd)、[NvN 测试](../../../godot_warcraft3/apps/game/encounter/tests/nvn.gd)和[战术聊天测试](../../../godot_warcraft3/apps/game/encounter/tests/tactics.gd)。

### 许可与交付清单

- **美术优先 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)**。可复制、修改和分发。每个入库文件仍建议保存作者、原始页面、版本、下载档、许可原文和修改记录，便于替换和追踪。尊重作者对原包转售和署名表述的要求。
- **工具和着色器按 [MIT](https://opensource.org/license/mit) 等原许可管理**。复制 MIT 代码时保留版权及许可声明，第三方纹理、字体和示例内容逐项登记。仓库根目录的 [GPLv3](../../../LICENSE) 和主工程快照的 [MIT](../../../godot_warcraft3/LICENSE) 分别记录，不给所有素材统一改标。
- **头像和技能图标也在迁移范围内**。优先从开放模型渲染原创头像。技能图标可用 [Game-icons.net](https://game-icons.net/) 的 SVG 做底稿，逐个核对作者及许可。适用 [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) 的图标附作者、作品出处、许可链接和修改说明。
- **公开包与本机包分开**。建议将已核实素材放入项目内独立目录，使用 .glb、.tscn、.tres 和纹理源文件。现有 [.gitignore](../../../godot_warcraft3/.gitignore) 排除了 .local、.scn 和部分原游戏格式。公开包的索引、场景和依赖应能从干净仓库重建，避免引用本机缓存、未获授权的商业游戏素材或付费包预览图。

**最终建议**　先以 Quaternius 同系列底模和护甲验证可换装，再做一场风格统一的 3v3。若免费版只有成套外观，先验证整套替换、独立武器和头盔，再决定是否需要分件源文件。把《龙之信条 2》用作换装设计参考，把《英雄联盟》用作俯视战斗可读性的验收参照。
