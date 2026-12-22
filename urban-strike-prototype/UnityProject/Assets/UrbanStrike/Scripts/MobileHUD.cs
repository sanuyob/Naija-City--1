using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace UrbanStrike
{
    public static class MobileControls
    {
        public static Vector2 MoveInput;
        public static Vector2 LookDelta;
        public static bool FireHeld;
        public static bool SprintHeld;
        public static bool CarBrake;
        private static bool reloadPressed;
        private static bool jumpPressed;
        private static bool interactPressed;

        public static bool ConsumeReload() { bool v = reloadPressed; reloadPressed = false; return v; }
        public static bool ConsumeJump() { bool v = jumpPressed; jumpPressed = false; return v; }
        public static bool ConsumeInteract() { bool v = interactPressed; interactPressed = false; return v; }
        public static Vector2 ConsumeLookDelta() { Vector2 v = LookDelta; LookDelta = Vector2.zero; return v; }
        public static void RequestReload() { reloadPressed = true; }
        public static void RequestJump() { jumpPressed = true; }
        public static void RequestInteract() { interactPressed = true; }
    }

    public class MobileHUD : MonoBehaviour
    {
        public Health playerHealth;
        public WeaponController weapon;
        public VehicleInteractor vehicleInteractor;
        public VehicleDamage vehicleDamage;
        private Text statusText;

        private void Start() { BuildUI(); }

        private void Update()
        {
            if (statusText == null) return;
            int hp = playerHealth != null ? playerHealth.CurrentHealth : 100;
            int ammo = weapon != null ? weapon.CurrentAmmo : 24;
            int reserve = weapon != null ? weapon.ReserveAmmo : 120;
            if (vehicleInteractor != null && vehicleInteractor.IsDriving && vehicleInteractor.CurrentVehicle != null)
            {
                CarController car = vehicleInteractor.CurrentVehicle;
                float carHp = vehicleDamage != null ? vehicleDamage.CurrentHealth : 100f;
                statusText.text = "URBAN STRIKE  /  SPEED " + car.SpeedKph.ToString("0") + " KM/H   CAR " + carHp.ToString("0") + "%";
            }
            else
            {
                statusText.text = "URBAN STRIKE  /  HP " + hp + "   AMMO " + ammo + "/" + reserve + "   F: ENTER / EXIT";
            }
        }

        private void BuildUI()
        {
            if (FindObjectOfType<EventSystem>() == null)
                new GameObject("EventSystem", typeof(EventSystem), typeof(StandaloneInputModule));

            GameObject canvasObject = new GameObject("Mobile HUD", typeof(Canvas), typeof(CanvasScaler), typeof(GraphicRaycaster));
            Canvas canvas = canvasObject.GetComponent<Canvas>();
            canvas.renderMode = RenderMode.ScreenSpaceOverlay;
            CanvasScaler scaler = canvasObject.GetComponent<CanvasScaler>();
            scaler.uiScaleMode = CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution = new Vector2(1920, 1080);

            statusText = CreateText(canvas.transform, "Status", new Vector2(0.5f, 0.95f), new Vector2(0.5f, 0.95f), new Vector2(-470f, -32f), new Vector2(940f, 64f), 28, TextAnchor.MiddleCenter);
            statusText.color = Color.white;
            statusText.text = "URBAN STRIKE  /  HP 100   AMMO 24/120";

            GameObject look = CreateImage(canvas.transform, "Look Area", new Vector2(0.48f, 0.15f), new Vector2(1f, 0.93f), new Color(0, 0, 0, 0.015f));
            look.AddComponent<TouchLookArea>();

            GameObject stick = CreateImage(canvas.transform, "Move Joystick", new Vector2(0.045f, 0.06f), new Vector2(0.22f, 0.33f), new Color(0.05f, 0.08f, 0.12f, 0.48f));
            RectTransform stickRect = stick.GetComponent<RectTransform>();
            stickRect.sizeDelta = new Vector2(180, 180);
            GameObject handle = CreateImage(stick.transform, "Handle", new Vector2(0.5f, 0.5f), new Vector2(0.5f, 0.5f), new Color(0.75f, 0.82f, 0.9f, 0.75f));
            RectTransform handleRect = handle.GetComponent<RectTransform>();
            handleRect.sizeDelta = new Vector2(78, 78);
            stick.AddComponent<VirtualJoystick>().handle = handleRect;

            GameObject fire = CreateButton(canvas.transform, "FIRE", new Vector2(0.84f, 0.08f), new Vector2(0.96f, 0.28f), new Color(0.72f, 0.12f, 0.08f, 0.82f));
            fire.AddComponent<MobileActionButton>().action = MobileActionButton.Action.Fire;
            GameObject reload = CreateButton(canvas.transform, "RELOAD", new Vector2(0.72f, 0.08f), new Vector2(0.82f, 0.18f), new Color(0.12f, 0.2f, 0.3f, 0.86f));
            reload.AddComponent<MobileActionButton>().action = MobileActionButton.Action.Reload;
            GameObject jump = CreateButton(canvas.transform, "JUMP", new Vector2(0.86f, 0.32f), new Vector2(0.95f, 0.43f), new Color(0.12f, 0.2f, 0.3f, 0.72f));
            jump.AddComponent<MobileActionButton>().action = MobileActionButton.Action.Jump;
            GameObject interact = CreateButton(canvas.transform, "DRIVE", new Vector2(0.63f, 0.08f), new Vector2(0.72f, 0.18f), new Color(0.12f, 0.38f, 0.32f, 0.86f));
            interact.AddComponent<MobileActionButton>().action = MobileActionButton.Action.Interact;
            GameObject brake = CreateButton(canvas.transform, "BRAKE", new Vector2(0.70f, 0.22f), new Vector2(0.82f, 0.34f), new Color(0.16f, 0.23f, 0.32f, 0.86f));
            brake.AddComponent<MobileActionButton>().action = MobileActionButton.Action.Brake;
        }

        private static GameObject CreateImage(Transform parent, string name, Vector2 min, Vector2 max, Color color)
        {
            GameObject go = new GameObject(name, typeof(RectTransform), typeof(Image));
            go.transform.SetParent(parent, false);
            RectTransform rect = go.GetComponent<RectTransform>();
            rect.anchorMin = min; rect.anchorMax = max;
            rect.offsetMin = Vector2.zero; rect.offsetMax = Vector2.zero;
            go.GetComponent<Image>().color = color;
            return go;
        }

        private static GameObject CreateButton(Transform parent, string label, Vector2 min, Vector2 max, Color color)
        {
            GameObject go = CreateImage(parent, label + " Button", min, max, color);
            Text text = CreateText(go.transform, label, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero, 22, TextAnchor.MiddleCenter);
            text.color = Color.white;
            return go;
        }

        private static Text CreateText(Transform parent, string name, Vector2 min, Vector2 max, Vector2 offsetMin, Vector2 size, int fontSize, TextAnchor align)
        {
            GameObject go = new GameObject(name, typeof(RectTransform), typeof(Text));
            go.transform.SetParent(parent, false);
            RectTransform rect = go.GetComponent<RectTransform>();
            rect.anchorMin = min; rect.anchorMax = max;
            rect.offsetMin = offsetMin; rect.offsetMax = size;
            Text text = go.GetComponent<Text>();
            text.font = Resources.GetBuiltinResource<Font>("Arial.ttf");
            text.fontSize = fontSize; text.alignment = align;
            text.horizontalOverflow = HorizontalWrapMode.Overflow;
            text.verticalOverflow = VerticalWrapMode.Overflow;
            return text;
        }
    }

    public class VirtualJoystick : MonoBehaviour, IPointerDownHandler, IDragHandler, IPointerUpHandler
    {
        public RectTransform handle;
        private RectTransform root;
        private float radius;

        private void Awake()
        {
            root = GetComponent<RectTransform>();
            radius = Mathf.Min(root.rect.width, root.rect.height) * 0.36f;
        }

        public void OnPointerDown(PointerEventData e) { OnDrag(e); }
        public void OnDrag(PointerEventData e)
        {
            if (!RectTransformUtility.ScreenPointToLocalPointInRectangle(root, e.position, e.pressEventCamera, out Vector2 local)) return;
            Vector2 value = Vector2.ClampMagnitude(local / Mathf.Max(1f, radius), 1f);
            MobileControls.MoveInput = value;
            if (handle != null) handle.anchoredPosition = value * radius;
        }
        public void OnPointerUp(PointerEventData e)
        {
            MobileControls.MoveInput = Vector2.zero;
            if (handle != null) handle.anchoredPosition = Vector2.zero;
        }
    }

    public class TouchLookArea : MonoBehaviour, IDragHandler
    {
        public void OnDrag(PointerEventData e) { MobileControls.LookDelta += e.delta; }
    }

    public class MobileActionButton : MonoBehaviour, IPointerDownHandler, IPointerUpHandler, IPointerClickHandler
    {
        public enum Action { Fire, Reload, Jump, Interact, Brake }
        public Action action;
        public void OnPointerDown(PointerEventData e)
        {
            if (action == Action.Fire) MobileControls.FireHeld = true;
            if (action == Action.Brake) MobileControls.CarBrake = true;
        }
        public void OnPointerUp(PointerEventData e)
        {
            if (action == Action.Fire) MobileControls.FireHeld = false;
            if (action == Action.Brake) MobileControls.CarBrake = false;
        }
        public void OnPointerClick(PointerEventData e)
        {
            if (action == Action.Reload) MobileControls.RequestReload();
            if (action == Action.Jump) MobileControls.RequestJump();
            if (action == Action.Interact) MobileControls.RequestInteract();
        }
    }
}