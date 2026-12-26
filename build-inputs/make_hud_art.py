"""Cuts the HUD pack into clean game textures. Run: python3 -I build-inputs/make_hud_art.py"""
import io, math, pathlib, zipfile
from PIL import Image, ImageChops, ImageDraw

DIR = pathlib.Path(__file__).resolve().parents[1] / "godot-project/assets/ui/hud"
PLAIN = ["01_player_portrait", "05_location_safe_zone", "06_parkour_yard_banner", "07_cash_balance"]
ROUND = ["08_shop_button", "09_inventory_button", "10_pause_button", "12_run_button",
         "14_hold_map_button", "15_drone_button", "16_melee_button", "17_jump_button",
         "18_slide_button", "20_fire_button"]


def circle(image, centre, radius):
    """Square crop of a disc with a smooth edge, dropping the screenshot fringe."""
    size = radius * 2
    crop = image.crop((centre[0] - radius, centre[1] - radius, centre[0] + radius, centre[1] + radius))
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    crop.putalpha(ImageChops.multiply(crop.getchannel("A"), mask.resize((size, size), Image.LANCZOS)))
    return crop


with zipfile.ZipFile(DIR / "alimosho_hud_png_pack.zip") as pack:
    def read(name):
        return Image.open(io.BytesIO(pack.read(name + ".png"))).convert("RGBA")

    for name in PLAIN:
        read(name).save(DIR / (name + ".png"), optimize=True)
    for name in ROUND:
        art = read(name)
        box = art.getchannel("A").point(lambda a: 255 if a > 128 else 0).getbbox()
        centre = ((box[0] + box[2]) // 2, (box[1] + box[3]) // 2)
        radius = min(box[2] - box[0], box[3] - box[1]) // 2 - 1
        circle(art, centre, radius).save(DIR / (name + ".png"), optimize=True)

    # The joystick has its knob baked in: split it so the knob can move.
    stick = read("13_movement_joystick")
    box = stick.getchannel("A").point(lambda a: 255 if a > 128 else 0).getbbox()
    centre = ((box[0] + box[2]) // 2, (box[1] + box[3]) // 2)
    knob_at, knob_radius = (153, 137), 58
    circle(stick, knob_at, knob_radius).save(DIR / "joystick_knob.png", optimize=True)
    # Cover the old knob with the typical colour of the ring around it.
    ring = [stick.getpixel((round(knob_at[0] + 72 * math.cos(i / 90 * math.pi)),
                            round(knob_at[1] + 72 * math.sin(i / 90 * math.pi)))) for i in range(180)]
    fill = tuple(sorted(p[c] for p in ring)[90] for c in range(4))
    soft = Image.new("L", (stick.width * 4, stick.height * 4), 0)
    ImageDraw.Draw(soft).ellipse([(knob_at[0] - 66) * 4, (knob_at[1] - 66) * 4,
                                  (knob_at[0] + 66) * 4, (knob_at[1] + 66) * 4], fill=255)
    base = Image.composite(Image.new("RGBA", stick.size, fill), stick, soft.resize(stick.size, Image.LANCZOS))
    circle(base, centre, min(box[2] - box[0], box[3] - box[1]) // 2 - 1).save(DIR / "joystick_base.png", optimize=True)
