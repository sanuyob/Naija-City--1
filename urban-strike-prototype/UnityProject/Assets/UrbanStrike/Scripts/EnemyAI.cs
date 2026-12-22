using UnityEngine;

namespace UrbanStrike
{
    [RequireComponent(typeof(CharacterController))]
    [RequireComponent(typeof(Health))]
    public class EnemyAI : MonoBehaviour
    {
        public Transform target;
        public bool isBoss;
        public float moveSpeed = 3.1f;
        public float attackRange = 19f;
        public float attackCooldown = 1.65f;
        public int attackDamage = 8;
        public float gravity = -22f;

        private CharacterController controller;
        private float nextAttack;
        private float verticalVelocity;
        private float strafeSign = 1f;

        private void Awake()
        {
            controller = GetComponent<CharacterController>();
            strafeSign = (GetInstanceID() & 1) == 0 ? 1f : -1f;
        }

        private void Update()
        {
            Health ownHealth = GetComponent<Health>();
            if ((ownHealth != null && ownHealth.IsDead) || target == null) return;

            Vector3 toTarget = target.position - transform.position;
            toTarget.y = 0f;
            float distance = toTarget.magnitude;
            if (distance < 0.1f) return;

            Vector3 forward = toTarget.normalized;
            transform.rotation = Quaternion.Slerp(transform.rotation, Quaternion.LookRotation(forward), 7f * Time.deltaTime);

            if (distance > attackRange * 0.75f)
            {
                Vector3 move = forward;
                Vector3 origin = transform.position + Vector3.up * 0.65f;
                if (Physics.SphereCast(origin, 0.38f, forward, out RaycastHit obstacle, 1.6f))
                {
                    Vector3 side = Vector3.Cross(Vector3.up, forward) * strafeSign;
                    move = (side + forward * 0.25f).normalized;
                }
                if (controller.isGrounded && verticalVelocity < 0f) verticalVelocity = -2f;
                verticalVelocity += gravity * Time.deltaTime;
                move *= moveSpeed;
                move.y = verticalVelocity;
                controller.Move(move * Time.deltaTime);
            }
            else
            {
                if (controller.isGrounded && verticalVelocity < 0f) verticalVelocity = -2f;
                verticalVelocity += gravity * Time.deltaTime;
                controller.Move(Vector3.up * verticalVelocity * Time.deltaTime);
            }

            if (distance <= attackRange && Time.time >= nextAttack && HasLineOfSight())
            {
                nextAttack = Time.time + attackCooldown;
                Health playerHealth = target.GetComponent<Health>();
                if (playerHealth != null) playerHealth.ApplyDamage(attackDamage);
            }
        }

        private bool HasLineOfSight()
        {
            Vector3 from = transform.position + Vector3.up * (isBoss ? 1.5f : 1.1f);
            Vector3 to = target.position + Vector3.up * 1.1f;
            Vector3 direction = to - from;
            if (Physics.Raycast(from, direction.normalized, out RaycastHit hit, direction.magnitude + 0.2f))
                return hit.transform == target || hit.transform.IsChildOf(target);
            return true;
        }
    }
}