"""Writes the civilians' editable Ara 3D Gen recipes.

    python3 build-inputs/make_civilian_recipes.py

Edit a recipe by hand afterwards if you like; running this again overwrites it.
"""
import json
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "godot-project/character-assets/ara/civilians"

# name: (seed, gender 1 = man, age, weight, muscle, height, skin tint, hair, beard, top, bottom, shoes, hat, accessories, extra)
PEOPLE = {
    "Amaka": (101, 0, 24, .42, .45, .52, "#ffffff", "box_braids", "none", "peplum_top", "pencil_skirt_midi", "heels", "none", ["bangles", "fine_pendant"], {}),
    "Chidi": (102, 1, 27, .45, .55, .62, "#f2e4d8", "waves", "stubble", "oversized_tee", "baggy_jeans", "sneakers", "none", ["watch", "headphones"], {}),
    "Mama_Ronke": (103, 0, 52, .72, .4, .45, "#e8d5c4", "cornrows", "none", "ankara_gown", "wrapper_long", "sandals", "none", ["gele", "coral_beads"], {}),
    "Baba_Sule": (104, 1, 68, .55, .35, .5, "#dfcab8", "buzz", "full_beard", "long_tunic", "trousers", "sandals", "none", ["fila_cap"], {"hairColor": "#8c8884", "beardColor": "#a6a29c"}),
    "Ngozi": (105, 0, 33, .5, .45, .55, "#ffffff", "toigo_blunt_bob", "none", "silk_blouse", "pencil_skirt_midi", "heels", "none", ["watch_gold", "pearl_necklace"], {}),
    "Emeka": (106, 1, 45, .68, .45, .55, "#ead9c9", "short01", "mustache_stubble", "suit_shirt_tie", "suit_trousers", "oxfords", "none", ["watch_silver"], {"jacket": "suit_jacket"}),
    "Officer_Musa": (107, 1, 34, .52, .65, .64, "#e6d2c0", "buzz", "none", "uniform_shirt_long", "uniform_trousers", "combat_boots", "none", ["beret", "utility_belt", "police_badge", "police_nameplate"], {"color": "#14171d"}),
    "Guard_Okon": (108, 1, 40, .6, .6, .58, "#dcc6b2", "skin_cut", "goatee", "uniform_shirt", "uniform_trousers", "combat_boots", "baseball_cap", ["utility_belt", "earpiece"], {"color": "#3a4657"}),
    "Nurse_Funmi": (109, 0, 29, .46, .42, .48, "#ffffff", "elvs_reverse_french_braid_bun", "none", "scrub_top", "trousers", "sneakers", "none", ["stethoscope", "medical_emblem"], {"color": "#2f8f86"}),
    "Bayo_Mechanic": (110, 1, 31, .5, .68, .56, "#d9c2ae", "afro01", "stubble", "singlet", "cargo_pants", "combat_boots", "none", ["arm_wraps"], {"color": "#33507a"}),
    "Ifeanyi_Builder": (111, 1, 37, .56, .72, .6, "#e2cdba", "buzz", "short_beard", "fatigue_shirt", "cargo_pants", "combat_boots", "hard_hat", ["reflective_vest", "gloves"], {}),
    "Tope_Rider": (112, 1, 23, .38, .5, .55, "#ecdccd", "crop_taper", "none", "football_shirt", "baggy_jeans", "sneakers", "none", ["open_face_helmet", "sport_gloves"], {"color": "#d98a1f"}),
    "Zainab_Student": (113, 0, 19, .38, .4, .46, "#f4e8dc", "braid01", "none", "school_shirt", "pencil_skirt_maxi", "shoes03", "none", [], {"carry": "backpack"}),
    "Iya_Bisi_Trader": (114, 0, 46, .66, .45, .42, "#e4cfbd", "cornrows", "none", "tank_top", "wrapper_long", "slides", "none", ["apron", "bead_necklace", "gele"], {"color": "#b4462c"}),
    "Aunty_Kemi": (115, 0, 38, .58, .42, .55, "#ffffff", "long01", "none", "lace_top", "wrapper_long", "heels", "none", ["gele", "gold_necklace", "bangles"], {"color": "#6d2f8f"}),
    "Alhaji_Bello": (116, 1, 55, .74, .38, .6, "#e0ccba", "skin_cut", "short_beard", "thobe", "trousers", "loafers", "none", ["fila_cap", "watch_gold"], {"color": "#e8e1cf"}),
}

# Colour goes on the top, and on a uniform's trousers with it.
for name, (seed, gender, age, weight, muscle, height, tint, hair, beard, top, bottom, shoes, hat, extras, more) in PEOPLE.items():
    params = {
        "name": name, "seed": seed, "gender": gender, "ageYears": age, "weight": weight, "muscle": muscle,
        "height": height, "proportions": .5, "african": 1, "asian": 0, "caucasian": 0,
        "skin": ("young" if age < 30 else "middleage" if age < 60 else "old") + "_african_" + ("male" if gender else "female"),
        "skinTint": tint, "eyes": "darkbrown", "hair": hair, "hairColor": more.get("hairColor", "#15110e"),
        "facialHair": beard, "beardColor": more.get("beardColor", "#15110e"), "outfit": "none", "top": top,
        "jacket": more.get("jacket", "none"), "bottom": bottom, "shoes": shoes, "hat": hat, "accessories": extras,
        "rig": "game", "detail": "low", "faceBones": False, "faceShapes": False, "speechShapes": False,
        "teeth": "teeth_base", "tongue": False, "weapon": "none",
    }
    if "color" in more:
        styles = {top: {"color": more["color"]}}
        if top.startswith("uniform"):
            styles[bottom] = {"color": more["color"]}
        params["garmentStyles"] = styles
    if "carry" in more:
        params["carry"] = more["carry"]
    recipe = {"$schema": "https://ara3dgen.com/schemas/character.v1.json", "kind": "ara-character", "version": 1, "params": params}
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / (name + ".json")).write_text(json.dumps(recipe, indent=2) + "\n")
print(len(PEOPLE), "recipes in", OUT)
