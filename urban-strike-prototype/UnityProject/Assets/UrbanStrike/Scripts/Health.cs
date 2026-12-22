using System;
using UnityEngine;

namespace UrbanStrike
{
    public class Health : MonoBehaviour
    {
        [Min(1)] public int maxHealth = 100;
        public int CurrentHealth { get; private set; }
        public bool IsDead { get; private set; }
        public event Action<Health> OnDied;

        private void Awake() { CurrentHealth = maxHealth; }

        public void ApplyDamage(int amount)
        {
            if (IsDead || amount <= 0) return;
            CurrentHealth = Mathf.Max(0, CurrentHealth - amount);
            if (CurrentHealth == 0)
            {
                IsDead = true;
                OnDied?.Invoke(this);
                EnemyAI enemy = GetComponent<EnemyAI>();
                if (enemy != null) enemy.enabled = false;
                PlayerMotor player = GetComponent<PlayerMotor>();
                if (player != null) player.enabled = false;
                Debug.Log(gameObject.name + " was defeated.");
                if (enemy != null) Destroy(gameObject, 1.5f);
            }
        }

        public void Heal(int amount)
        {
            if (IsDead || amount <= 0) return;
            CurrentHealth = Mathf.Min(maxHealth, CurrentHealth + amount);
        }
    }
}