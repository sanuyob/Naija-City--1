using UnityEngine;

namespace UrbanStrike
{
    public class WeaponController : MonoBehaviour
    {
        public Camera aimCamera;
        public int magazineSize = 24;
        public int damage = 25;
        public float range = 65f;
        public float shotsPerSecond = 5.5f;

        public int CurrentAmmo { get; private set; }
        public int ReserveAmmo { get; private set; } = 120;
        private float nextShotTime;

        private void Awake() { CurrentAmmo = magazineSize; }

        private void Update()
        {
            bool firing = MobileControls.FireHeld || Input.GetMouseButton(0);
            if (firing && Time.time >= nextShotTime) Fire();
            if (MobileControls.ConsumeReload() || Input.GetKeyDown(KeyCode.R)) Reload();
        }

        public void Fire()
        {
            if (Time.time < nextShotTime) return;
            if (CurrentAmmo <= 0) { Reload(); return; }
            if (aimCamera == null) aimCamera = Camera.main;
            if (aimCamera == null) return;

            nextShotTime = Time.time + 1f / Mathf.Max(0.1f, shotsPerSecond);
            CurrentAmmo--;
            Ray ray = aimCamera.ViewportPointToRay(new Vector3(0.5f, 0.5f, 0f));
            if (Physics.Raycast(ray, out RaycastHit hit, range))
            {
                Health health = hit.collider.GetComponentInParent<Health>();
                if (health != null && health.gameObject != transform.root.gameObject)
                    health.ApplyDamage(damage);
            }
            Debug.DrawRay(ray.origin, ray.direction * range, Color.yellow, 0.12f);
        }

        public void Reload()
        {
            if (CurrentAmmo == magazineSize || ReserveAmmo <= 0) return;
            int loaded = Mathf.Min(magazineSize - CurrentAmmo, ReserveAmmo);
            CurrentAmmo += loaded;
            ReserveAmmo -= loaded;
        }
    }
}