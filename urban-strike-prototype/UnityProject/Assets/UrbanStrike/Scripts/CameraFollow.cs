using UnityEngine;

namespace UrbanStrike
{
    public class CameraFollow : MonoBehaviour
    {
        public Transform target;
        public float distance = 5.2f;
        public float smooth = 12f;
        private float pitch = 12f;

        public void SetPitch(float value) { pitch = Mathf.Clamp(value, -5f, 42f); }

        private void LateUpdate()
        {
            if (target == null) return;
            Quaternion orbit = Quaternion.Euler(pitch, target.eulerAngles.y, 0f);
            Vector3 focus = target.position + Vector3.up * 1.35f;
            Vector3 desired = focus - orbit * Vector3.forward * distance + Vector3.up * 0.35f;
            transform.position = Vector3.Lerp(transform.position, desired, 1f - Mathf.Exp(-smooth * Time.deltaTime));
            transform.rotation = Quaternion.LookRotation(focus - transform.position, Vector3.up);
        }
    }
}