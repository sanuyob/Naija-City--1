using UnityEngine;

namespace UrbanStrike
{
    [RequireComponent(typeof(Rigidbody))]
    public class CarController : MonoBehaviour
    {
        [System.Serializable]
        public class WheelUnit
        {
            public WheelCollider collider;
            public Transform visual;
            public bool steering;
            public bool driven;
        }

        public WheelUnit[] wheels = new WheelUnit[4];
        public Transform seatAnchor;
        public Transform exitAnchor;
        public VehicleInteractor interactor;
        public float motorTorque = 1450f;
        public float brakeTorque = 3200f;
        public float maxSteerAngle = 31f;
        public float maxSpeedKph = 125f;
        public float downforce = 32f;

        public float SpeedKph => body != null ? body.velocity.magnitude * 3.6f : 0f;
        public bool IsDestroyed { get; set; }
        private Rigidbody body;
        private float steerInput;
        private float throttleInput;
        private bool braking;

        private void Awake()
        {
            body = GetComponent<Rigidbody>();
            body.mass = 1250f;
            body.centerOfMass = new Vector3(0f, -0.48f, 0f);
            body.drag = 0.015f;
            body.angularDrag = 0.7f;
            body.interpolation = RigidbodyInterpolation.Interpolate;
            body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;
        }

        private void Update()
        {
            if (IsDestroyed || interactor == null || !interactor.IsDriving)
            {
                throttleInput = 0f;
                steerInput = 0f;
                braking = false;
                UpdateWheelVisuals();
                return;
            }
            throttleInput = Mathf.Clamp(Input.GetAxisRaw("Vertical") + MobileControls.MoveInput.y, -1f, 1f);
            steerInput = Mathf.Clamp(Input.GetAxisRaw("Horizontal") + MobileControls.MoveInput.x, -1f, 1f);
            braking = Input.GetKey(KeyCode.Space) || MobileControls.CarBrake;
            UpdateWheelVisuals();
        }

        private void FixedUpdate()
        {
            if (body == null) return;
            float forwardSpeed = Vector3.Dot(body.velocity, transform.forward);
            float speedFactor = Mathf.InverseLerp(maxSpeedKph, 0f, SpeedKph);
            float steerLimit = Mathf.Lerp(maxSteerAngle * 0.35f, maxSteerAngle, Mathf.InverseLerp(95f, 8f, SpeedKph));

            foreach (WheelUnit wheel in wheels)
            {
                if (wheel == null || wheel.collider == null) continue;
                if (wheel.steering) wheel.collider.steerAngle = steerInput * steerLimit;
                if (wheel.driven)
                {
                    float torque = SpeedKph < maxSpeedKph || throttleInput < 0f ? throttleInput * motorTorque * speedFactor : 0f;
                    wheel.collider.motorTorque = torque;
                }
                wheel.collider.brakeTorque = braking ? brakeTorque : (Mathf.Abs(throttleInput) < 0.03f ? 90f : 0f);
            }

            if (SpeedKph > 2f)
                body.AddForce(-transform.up * downforce * body.velocity.magnitude, ForceMode.Force);

            if (Mathf.Abs(forwardSpeed) < 0.5f && Mathf.Abs(throttleInput) < 0.05f)
                body.AddRelativeTorque(0f, -body.angularVelocity.y * 0.25f, 0f, ForceMode.Acceleration);
        }

        private void UpdateWheelVisuals()
        {
            foreach (WheelUnit wheel in wheels)
            {
                if (wheel == null || wheel.collider == null || wheel.visual == null) continue;
                wheel.collider.GetWorldPose(out Vector3 position, out Quaternion rotation);
                wheel.visual.SetPositionAndRotation(position, rotation);
            }
        }

        public void SetDriverInput(float throttle, float steering, bool brake)
        {
            throttleInput = Mathf.Clamp(throttle, -1f, 1f);
            steerInput = Mathf.Clamp(steering, -1f, 1f);
            braking = brake;
        }
    }
}