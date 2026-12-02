import json
import os
import subprocess
from google import genai
from pydantic import BaseModel


class ShotMoment(BaseModel):
    label: str
    timestamp_sec: float


class ShotList(BaseModel):
    shots: list[ShotMoment]


def extract_shots(video_path: str, out_dir: str = "./wowengine_shots") -> None:
    api_key = os.environ.get("GEMINI_API_KEY")
    if not api_key:
        raise RuntimeError("Set GEMINI_API_KEY in your environment before running extract_shots.py")

    os.makedirs(out_dir, exist_ok=True)
    with genai.Client(api_key=api_key) as client:
        uploaded = client.files.upload(file=video_path)
        prompt = (
            "Return exact timestamps in seconds for clear, unoccluded WOWEngine UI screens, "
            "matrices, tooltips, or configuration panels in this video."
        )
        resp = client.models.generate_content(
            model="gemini-2.5-flash",
            contents=[uploaded, prompt],
            config={
                "response_mime_type": "application/json",
                "response_schema": ShotList,
            },
        )

    data = json.loads(resp.text or "{}")
    for idx, shot in enumerate(data.get("shots", []), start=1):
        ts = float(shot["timestamp_sec"])
        safe_name = "".join(c if c.isalnum() or c in "-_" else "_" for c in shot["label"])
        out_file = os.path.join(out_dir, f"shot_{idx:02d}_{safe_name}.png")
        subprocess.run(
            ["ffmpeg", "-y", "-ss", str(ts), "-i", video_path, "-frames:v", "1", "-q:v", "2", out_file],
            check=True,
        )


if __name__ == "__main__":
    extract_shots(r".\recording.mp4")
