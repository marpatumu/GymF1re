"""Build ExerciseCatalog.json, MediaManifest.json (schema v2), and the offline/cloud media release pack."""
from __future__ import annotations

import hashlib
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OLD_CATALOG_PATH = ROOT / "Resources" / "Media" / "ExerciseVideoCatalog.json"
OUT_EXERCISE_CATALOG = ROOT / "Sources" / "Core" / "Resources" / "ExerciseCatalog.json"
OUT_MEDIA_MANIFEST = ROOT / "Resources" / "Media" / "MediaManifest.json"

EXERCISES_SPEC = [
    # Chest (6)
    {
        "id": "chest-smith-flat-press",
        "name": "史密斯平板卧推",
        "muscle": "胸",
        "secondaryMuscles": ["三头", "肩"],
        "equipment": ["史密斯机", "平板凳"],
        "role": "复合主项",
        "movementPattern": "horizontal-press",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 150,
        "technique": "设好凳位与安全限位，沉肩稳定，离心 2 秒可控下放至胸骨中段，爆发推起。",
        "recordingRule": "记录两侧外加杠铃片合计（不含杆重）",
        "alternativeIDs": ["chest-dumbbell-flat-press", "chest-machine-incline-press"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
            {"bucket": "三头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩前束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7667176928184454436",
        "status": "active",
    },
    {
        "id": "chest-dumbbell-incline-press",
        "name": "上斜哑铃卧推",
        "muscle": "胸",
        "secondaryMuscles": ["三头", "肩"],
        "equipment": ["哑铃", "上斜凳"],
        "role": "复合辅助",
        "movementPattern": "incline-press",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "30° 上斜凳，肩胛微收贴凳，肘部内收 30°–45°，充分感受上胸深拉后平稳推起。",
        "recordingRule": "哑铃记录单只重量",
        "alternativeIDs": ["chest-machine-incline-press", "chest-dumbbell-flat-press"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
            {"bucket": "三头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩前束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7667176928184454436",
        "status": "active",
    },
    {
        "id": "chest-pec-deck-fly",
        "name": "蝴蝶机夹胸",
        "muscle": "胸",
        "secondaryMuscles": [],
        "equipment": ["固定器械"],
        "role": "单关节孤立",
        "movementPattern": "horizontal-adduction",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 90,
        "technique": "调好座高使握把对准胸中段，微屈肘以大臂带动向中线夹合，顶峰停顿 1 秒慢放。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["chest-high-cable-fly"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7640892819325930761",
        "status": "active",
    },
    {
        "id": "chest-machine-incline-press",
        "name": "器械坐姿上斜推胸",
        "muscle": "胸",
        "secondaryMuscles": ["三头", "肩"],
        "equipment": ["固定器械"],
        "role": "复合主项",
        "movementPattern": "incline-press",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "调好座高对齐上胸发力轨迹，背部紧贴靠垫，稳态轨道专注上胸收缩。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["chest-dumbbell-incline-press", "chest-smith-flat-press"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
            {"bucket": "三头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩前束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7640892819325930761",
        "status": "active",
    },
    {
        "id": "chest-dumbbell-flat-press",
        "name": "哑铃平板卧推",
        "muscle": "胸",
        "secondaryMuscles": ["三头", "肩"],
        "equipment": ["哑铃", "平板凳"],
        "role": "复合辅助",
        "movementPattern": "horizontal-press",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "核心收紧脚踩实，下放至胸肌充分拉长，保持手腕中立对齐前臂，控制节奏推起。",
        "recordingRule": "哑铃记录单只重量",
        "alternativeIDs": ["chest-smith-flat-press", "chest-dumbbell-incline-press"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
            {"bucket": "三头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩前束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7640892819325930761",
        "status": "active",
    },
    {
        "id": "chest-high-cable-fly",
        "name": "高位绳索向下夹胸",
        "muscle": "胸",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "decline-adduction",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "高位滑轮前跨半步稳定躯干，沿斜下弧线向腹前夹合，全程保持绳索恒定张力。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["chest-pec-deck-fly"],
        "volumeContributions": [
            {"bucket": "胸", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7646413042896724473",
        "status": "active",
    },
    # Back (5)
    {
        "id": "back-pronated-wide-lat-pulldown",
        "name": "宽距正握高位下拉",
        "muscle": "背",
        "secondaryMuscles": ["二头", "肩"],
        "equipment": ["高位下拉机"],
        "role": "复合主项",
        "movementPattern": "vertical-pull",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 150,
        "technique": "正握略宽于肩，先下沉肩胛再以手肘向下带动拉至上胸，顶峰微停避免后仰借力。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["back-neutral-close-lat-pulldown", "back-pronated-cable-row"],
        "volumeContributions": [
            {"bucket": "背", "weight": 1.0, "isDirect": True},
            {"bucket": "二头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩后束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7671541012209406373",
        "status": "active",
    },
    {
        "id": "back-neutral-close-cable-row",
        "name": "窄距对握坐姿绳索划船",
        "muscle": "背",
        "secondaryMuscles": ["二头", "肩"],
        "equipment": ["龙门架绳索"],
        "role": "复合辅助",
        "movementPattern": "horizontal-pull",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "双脚踩稳脊柱中立，手肘贴身沿低位拉向肚脐，感受下背阔与中背挤压，离心慢放。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["back-pronated-cable-row", "back-neutral-close-lat-pulldown"],
        "volumeContributions": [
            {"bucket": "背", "weight": 1.0, "isDirect": True},
            {"bucket": "二头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩后束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7671541012209406373",
        "status": "active",
    },
    {
        "id": "back-straight-arm-pulldown",
        "name": "直臂绳索下压",
        "muscle": "背",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "shoulder-extension",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "俯身微屈髋，肘部微屈锁定角度，以背阔肌带动横杆压向大腿前侧，减少二头代偿。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["back-neutral-close-lat-pulldown"],
        "volumeContributions": [
            {"bucket": "背", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7671541012209406373",
        "status": "active",
    },
    {
        "id": "back-neutral-close-lat-pulldown",
        "name": "窄距对握高位下拉",
        "muscle": "背",
        "secondaryMuscles": ["二头", "肩"],
        "equipment": ["高位下拉机"],
        "role": "复合辅助",
        "movementPattern": "vertical-pull",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "对握窄把，肘部沿身前垂直向下拉至胸骨下缘，充分拉伸与收缩背阔肌下段。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["back-pronated-wide-lat-pulldown", "back-neutral-close-cable-row"],
        "volumeContributions": [
            {"bucket": "背", "weight": 1.0, "isDirect": True},
            {"bucket": "二头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩后束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7671541012209406373",
        "status": "active",
    },
    {
        "id": "back-pronated-cable-row",
        "name": "正握坐姿绳索划船",
        "muscle": "背",
        "secondaryMuscles": ["二头", "肩"],
        "equipment": ["龙门架绳索"],
        "role": "复合主项",
        "movementPattern": "horizontal-pull",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 120,
        "technique": "正握把略高于肘拉向上腹与下胸之间，主动后缩肩胛主攻上背菱形肌与中斜方。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["back-neutral-close-cable-row", "back-pronated-wide-lat-pulldown"],
        "volumeContributions": [
            {"bucket": "背", "weight": 1.0, "isDirect": True},
            {"bucket": "二头", "weight": 0.5, "isDirect": False},
            {"bucket": "肩后束", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7600619216958695537",
        "status": "active",
    },
    # Shoulders (5)
    {
        "id": "shoulder-seated-dumbbell-press",
        "name": "坐姿哑铃推肩",
        "muscle": "肩",
        "secondaryMuscles": ["三头"],
        "equipment": ["哑铃", "上斜凳"],
        "role": "复合主项",
        "movementPattern": "vertical-press",
        "loadMode": "external",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 150,
        "technique": "高靠背坐稳核心收紧，大臂置于肩胛平面（略前倾约 30°），下放至耳侧垂直推起。",
        "recordingRule": "哑铃记录单只重量",
        "alternativeIDs": ["shoulder-dumbbell-lateral-raise"],
        "volumeContributions": [
            {"bucket": "肩前束", "weight": 1.0, "isDirect": True},
            {"bucket": "肩中束", "weight": 0.5, "isDirect": False},
            {"bucket": "三头", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7640800197064572005",
        "status": "active",
    },
    {
        "id": "shoulder-dumbbell-lateral-raise",
        "name": "哑铃侧平举",
        "muscle": "肩",
        "secondaryMuscles": [],
        "equipment": ["哑铃"],
        "role": "单关节孤立",
        "movementPattern": "lateral-abduction",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "躯干微前倾稳定，手肘引导向两侧斜前方抬至与肩同高，强化中束顶峰短缩位。",
        "recordingRule": "哑铃记录单只重量",
        "alternativeIDs": ["shoulder-single-cable-lateral-raise"],
        "volumeContributions": [
            {"bucket": "肩中束", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7573393996026842431",
        "status": "active",
    },
    {
        "id": "shoulder-single-cable-lateral-raise",
        "name": "单侧绳索侧平举",
        "muscle": "肩",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "lateral-abduction",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "绳轮调至手腕高度，另一手扶架稳定，单侧平稳拉起并在底部保持中束拉长位张力。",
        "recordingRule": "记录单侧标示负重（每侧完成目标次数）",
        "alternativeIDs": ["shoulder-dumbbell-lateral-raise"],
        "volumeContributions": [
            {"bucket": "肩中束", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7573393996026842431",
        "status": "active",
    },
    {
        "id": "shoulder-reverse-pec-deck",
        "name": "蝴蝶机反向飞鸟",
        "muscle": "肩",
        "secondaryMuscles": [],
        "equipment": ["固定器械"],
        "role": "单关节孤立",
        "movementPattern": "horizontal-abduction",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "胸贴靠垫沉肩不耸肩，大臂向两侧弧形展开孤立后束，避免肩胛过度夹背代偿。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["shoulder-standing-rope-face-pull"],
        "volumeContributions": [
            {"bucket": "肩后束", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7573393996026842431",
        "status": "active",
    },
    {
        "id": "shoulder-standing-rope-face-pull",
        "name": "站姿绳索面拉",
        "muscle": "肩",
        "secondaryMuscles": ["背"],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "external-rotation-pull",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "滑轮略高于胸，双手拉向额头两侧同时顺势外旋肩关节，强化后束与肩袖稳定。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["shoulder-reverse-pec-deck"],
        "volumeContributions": [
            {"bucket": "肩后束", "weight": 1.0, "isDirect": True},
            {"bucket": "背", "weight": 0.5, "isDirect": False},
        ],
        "sourceURL": "https://www.douyin.com/video/7640800197064572005",
        "status": "active",
    },
    # Triceps (2)
    {
        "id": "triceps-rope-pushdown",
        "name": "三头绳索下压",
        "muscle": "三头",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "elbow-extension",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "大臂贴身固定不动，纯粹伸肘向下并略向两侧分开绳头，顶峰收紧离心慢放。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["triceps-single-cable-kickback"],
        "volumeContributions": [
            {"bucket": "三头", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7637824322236662715",
        "status": "active",
    },
    {
        "id": "triceps-single-cable-kickback",
        "name": "单臂绳索肩伸位臂屈伸",
        "muscle": "三头",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "elbow-extension",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "俯身撑架使大臂稳固于身侧后方，伸肘至三头长头顶峰短缩并控制回放。",
        "recordingRule": "记录单侧标示负重（每侧完成目标组次）",
        "alternativeIDs": ["triceps-rope-pushdown"],
        "volumeContributions": [
            {"bucket": "三头", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7516507151537753344",
        "status": "active",
    },
    # Biceps (2)
    {
        "id": "biceps-seated-dumbbell-curl",
        "name": "坐姿哑铃弯举",
        "muscle": "二头",
        "secondaryMuscles": [],
        "equipment": ["哑铃", "上斜凳"],
        "role": "单关节孤立",
        "movementPattern": "elbow-flexion",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "坐稳沉肩固定上臂，旋后掌心向上平稳弯举并慢放 2 秒，禁止躯干前后借力。",
        "recordingRule": "哑铃记录单只重量",
        "alternativeIDs": ["biceps-standing-rope-hammer-curl"],
        "volumeContributions": [
            {"bucket": "二头", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7516507151537753344",
        "status": "active",
    },
    {
        "id": "biceps-standing-rope-hammer-curl",
        "name": "站姿绳索锤式弯举",
        "muscle": "二头",
        "secondaryMuscles": [],
        "equipment": ["龙门架绳索"],
        "role": "单关节孤立",
        "movementPattern": "elbow-flexion",
        "loadMode": "external",
        "weightStepHalfKg": 2,
        "defaultRestSeconds": 75,
        "technique": "对握绳把保持拳眼朝上，上臂贴近体侧稳定弯举，强化肱肌与肱桡肌厚度。",
        "recordingRule": "按同一器械标示记录",
        "alternativeIDs": ["biceps-seated-dumbbell-curl"],
        "volumeContributions": [
            {"bucket": "二头", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7641931461406248238",
        "status": "active",
    },
    # Abs (6)
    {
        "id": "abs-knee-reach-crunch",
        "name": "摸膝卷腹",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "trunk-flexion",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "仰卧屈膝下腰贴地，吐气卷起胸椎使指尖滑向膝盖，顶端停顿 1 秒慢落。",
        "recordingRule": "徒手动作外加重量记 0 kg",
        "alternativeIDs": ["abs-hammer-crunch", "abs-seated-v-crunch"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
    {
        "id": "abs-hammer-crunch",
        "name": "锤式卷腹",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "trunk-flexion",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "双手合握随上背卷起向前上方延伸，专注腹直肌上段收缩而非甩臂起坐。",
        "recordingRule": "徒手动作外加重量记 0 kg",
        "alternativeIDs": ["abs-knee-reach-crunch", "abs-seated-v-crunch"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
    {
        "id": "abs-alternating-heel-touch",
        "name": "交替触踝",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "lateral-flexion",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "微卷上背离地，躯干侧屈交替轻触同侧脚踝，左右合计 20 次保持腹斜肌张力。",
        "recordingRule": "徒手动作外加重量记 0 kg（每侧 10 次）",
        "alternativeIDs": ["abs-bicycle-crunch"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
    {
        "id": "abs-seated-v-crunch",
        "name": "坐姿 V 字卷腹",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "trunk-flexion",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "坐姿微后倾双手在后轻撑，吐气同步收膝卷胸形成 V 字挤压全腹，慢速伸展。",
        "recordingRule": "徒手动作外加重量记 0 kg",
        "alternativeIDs": ["abs-knee-reach-crunch", "abs-supine-leg-raise"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
    {
        "id": "abs-supine-leg-raise",
        "name": "仰卧举腿",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "reverse-flexion",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "仰卧下背压实垫面，控制骨盆后倾卷起下腹抬腿，离心 2 秒缓降避免腰部反弓。",
        "recordingRule": "徒手动作外加重量记 0 kg",
        "alternativeIDs": ["abs-seated-v-crunch"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
    {
        "id": "abs-bicycle-crunch",
        "name": "仰卧蹬车",
        "muscle": "腹",
        "secondaryMuscles": [],
        "equipment": ["徒手"],
        "role": "核心控制",
        "movementPattern": "trunk-rotation",
        "loadMode": "bodyweight",
        "weightStepHalfKg": 5,
        "defaultRestSeconds": 60,
        "technique": "上身旋转配合对侧肘膝靠近，左右合计 20 次，慢速控制不拉拽颈部。",
        "recordingRule": "徒手动作外加重量记 0 kg（每侧 10 次）",
        "alternativeIDs": ["abs-alternating-heel-touch"],
        "volumeContributions": [
            {"bucket": "腹", "weight": 1.0, "isDirect": True},
        ],
        "sourceURL": "https://www.douyin.com/video/7270744287271210255",
        "status": "active",
    },
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def build_all(release_dir: Path, source_media_dir: Path | None = None) -> None:
    media_src = source_media_dir or (ROOT / "Resources" / "Media")
    old_data = json.loads(OLD_CATALOG_PATH.read_text(encoding="utf-8"))
    old_videos = old_data["videos"]

    # 1. Write ExerciseCatalog.json (bundled inside Core & release pack)
    catalog_doc = {
        "format": "gymf1re-exercise-catalog",
        "schemaVersion": 1,
        "contentVersion": 1,
        "minAppVersion": "1.5.0",
        "exercises": EXERCISES_SPEC,
    }
    OUT_EXERCISE_CATALOG.parent.mkdir(parents=True, exist_ok=True)
    catalog_text = json.dumps(catalog_doc, ensure_ascii=False, indent=2) + "\n"
    OUT_EXERCISE_CATALOG.write_text(catalog_text, encoding="utf-8")

    # 2. Prepare release pack directories (cloud + local iPhone Files App import pack)
    v_dir = release_dir / "v"
    p_dir = release_dir / "p"
    v_dir.mkdir(parents=True, exist_ok=True)
    p_dir.mkdir(parents=True, exist_ok=True)

    manifest_entries = []
    bundled_posters_dir = ROOT / "Resources" / "Media" / "Posters"
    bundled_posters_dir.mkdir(parents=True, exist_ok=True)

    for item in old_videos:
        ex_id = item["exerciseID"]
        old_sha = item["sha256"]
        src_mp4 = media_src / f"{old_sha}.mp4"
        src_jpg = media_src / f"{old_sha}.jpg"
        assert src_mp4.is_file(), f"Missing source MP4: {src_mp4}"
        assert src_jpg.is_file(), f"Missing source JPG: {src_jpg}"

        v_sha = sha256_file(src_mp4)
        assert v_sha == old_sha, f"SHA mismatch for {ex_id}: {v_sha} != {old_sha}"
        v_size = src_mp4.stat().st_size

        p_sha = sha256_file(src_jpg)
        p_size = src_jpg.stat().st_size

        shutil.copy2(src_mp4, v_dir / f"{v_sha}.mp4")
        shutil.copy2(src_jpg, p_dir / f"{p_sha}.jpg")
        shutil.copy2(src_jpg, bundled_posters_dir / f"{p_sha}.jpg")

        manifest_entries.append({
            "exerciseID": ex_id,
            "video": {
                "sha256": v_sha,
                "byteCount": v_size,
                "path": f"v/{v_sha}.mp4",
            },
            "poster": {
                "sha256": p_sha,
                "byteCount": p_size,
                "path": f"p/{p_sha}.jpg",
            },
            "author": item.get("author", ""),
            "sourceURL": item.get("sourceURL", ""),
            "sourceStart": item.get("sourceStart", 0),
            "sourceEnd": item.get("sourceEnd", 0),
        })

    manifest_doc = {
        "format": "gymf1re-media-manifest",
        "schemaVersion": 2,
        "contentVersion": 1,
        "minAppVersion": "1.5.0",
        "entries": manifest_entries,
    }
    manifest_text = json.dumps(manifest_doc, ensure_ascii=False, indent=2) + "\n"
    OUT_MEDIA_MANIFEST.write_text(manifest_text, encoding="utf-8")

    # Copy manifests into release pack (both canonical names and root JSONs for Worker + local import)
    (release_dir / "ExerciseCatalog.json").write_text(catalog_text, encoding="utf-8")
    (release_dir / "MediaManifest.json").write_text(manifest_text, encoding="utf-8")

    total_v = sum(e["video"]["byteCount"] for e in manifest_entries)
    total_p = sum(e["poster"]["byteCount"] for e in manifest_entries)
    print(f"Built ExerciseCatalog.json ({len(EXERCISES_SPEC)} exercises)")
    print(f"Built MediaManifest.json ({len(manifest_entries)} entries: videos={total_v} B, posters={total_p} B)")
    print(f"Exported media release pack -> {release_dir}")


if __name__ == "__main__":
    rel = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(r"D:\Codex\downloads\gymf1re\GymF1re-Media-v1")
    src = Path(sys.argv[2]) if len(sys.argv) > 2 else None
    build_all(rel, src)
