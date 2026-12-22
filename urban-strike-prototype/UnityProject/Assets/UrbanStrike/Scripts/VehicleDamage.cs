using UnityEngine;

namespace UrbanStrike
{
    [RequireComponent(typeof(CarController))]
    [RequireComponent(typeof(Rigidbody))]
    public class VehicleDamage : MonoBehaviour
    {
        [Min(1)] public float maxHealth = 100f;
        public float collisionThreshold = 5f;
        public float damagePerImpact = 2.2f;
        public Renderer[] bodyRenderers;

        public float CurrentHealth { get; private set; }
        public bool IsDestroyed { get; private set; }
        private CarController controller;
        private Rigidbody body;
        private Color[] originalColors;

        private void Awake()
        {
            CurrentHealth = maxHealth;
            controller = GetComponent<CarController>();
            body = GetComponent<Rigidbody>();
            originalColors = new Color[bodyRenderers.Length];
            for (int i = 0; i < bodyRenderers.Length; i++)
                if (bodyRenderers[i] != null) originalColors[i] = bodyRenderers[i].material.color;
        }

        private void OnCollisionEnter(Collision collision)
        {
            if (IsDestroyed || collision == null) return;
            float impactSpeed = collision.relativeVelocity.magnitude;
            if (impactSpeed < collisionThreshold) return;

            float impulseDamage = Mathf.Max(0f, (impactSpeed - collisionThreshold) * damagePerImpact);
            ApplyDamage(impulseDamage);
            Debug.Log("Vehicle impact: " + impactSpeed.ToString("0.0") + " m/s, damage " + impulseDamage.ToString("0"));
        }

        public void ApplyDamage(float amount)
        {
            if (IsDestroyed || amount <= 0f) return;
            CurrentHealth = Mathf.Max(0f, CurrentHealth - amount);
            float damage01 = 1f - CurrentHealth / maxHealth;
            for (int i = 0; i < bodyRenderers.Length; i++)
            {
                Renderer r = bodyRenderers[i];
                if (r == null) continue;
                Color damaged = Color.Lerp(originalColors[i], new Color(0.18f, 0.12f, 0.10f), damage01 * 0.72f);
                r.material.color = damaged;
            }

            if (CurrentHealth <= 0f)
            {
                IsDestroyed = true;
                controller.IsDestroyed = true;
                Debug.Log("Vehicle disabled. Exit and repair it before driving again.");
            }
        }

        public void Repair()
        {
            CurrentHealth = maxHealth;
            IsDestroyed = false;
            controller.IsDestroyed = false;
            for (int i = 0; i < bodyRenderers.Length; i++)
                if (bodyRenderers[i] != null) bodyRenderers[i].material.color = originalColors[i];
        }
    }
}