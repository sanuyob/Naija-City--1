using UnityEngine;

namespace UrbanStrike
{
    [RequireComponent(typeof(CharacterController))]
    public class PlayerMotor : MonoBehaviour
    {
        public float moveSpeed = 5.5f;
        public float sprintSpeed = 8f;
        public float gravity = -22f;
        public float jumpHeight = 1.1f;
        public float mouseSensitivity = 2.2f;
        public CameraFollow cameraFollow;

        private CharacterController controller;
        private float verticalVelocity;
        private float yaw;
        private float pitch = 12f;

        private void Awake()
        {
            controller = GetComponent<CharacterController>();
            yaw = transform.eulerAngles.y;
        }

        private void Update()
        {
            Health health = GetComponent<Health>();
            if (health != null && health.IsDead) return;

            Vector2 move = MobileControls.MoveInput;
            float x = Mathf.Clamp(Input.GetAxisRaw("Horizontal") + move.x, -1f, 1f);
            float z = Mathf.Clamp(Input.GetAxisRaw("Vertical") + move.y, -1f, 1f);

            float lookX = 0f;
            float lookY = 0f;
            if (!Application.isMobilePlatform && Input.GetMouseButton(1))
            {
                lookX += Input.GetAxis("Mouse X") * mouseSensitivity;
                lookY += Input.GetAxis("Mouse Y") * mouseSensitivity;
            }
            Vector2 touchLook = MobileControls.ConsumeLookDelta();
            lookX += touchLook.x * 0.12f;
            lookY += touchLook.y * 0.12f;

            yaw += lookX;
            pitch = Mathf.Clamp(pitch - lookY, -5f, 42f);
            transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            if (cameraFollow != null) cameraFollow.SetPitch(pitch);

            Vector3 direction = transform.right * x + transform.forward * z;
            if (direction.sqrMagnitude > 1f) direction.Normalize();

            float speed = (Input.GetKey(KeyCode.LeftShift) || MobileControls.SprintHeld) ? sprintSpeed : moveSpeed;
            if (controller.isGrounded && verticalVelocity < 0f) verticalVelocity = -2f;
            if ((Input.GetKeyDown(KeyCode.Space) || MobileControls.ConsumeJump()) && controller.isGrounded)
                verticalVelocity = Mathf.Sqrt(jumpHeight * -2f * gravity);

            verticalVelocity += gravity * Time.deltaTime;
            Vector3 velocity = direction * speed;
            velocity.y = verticalVelocity;
            controller.Move(velocity * Time.deltaTime);
        }
    }
}