# Reproducing the optional speech fixtures

These developer tools are independent of the Mac app. The app already includes the three sample chapters. Run from the repository root with Python 3.10 or newer. Use a local environment containing PyTorch, Kokoro, safetensors, numpy, soundfile and the associated English language assets. Set KOKORO_DIR to a trusted local Kokoro-82M snapshot with config.json, kokoro-v1_0.safetensors and voices/am_michael.safetensors and voices/af_heart.safetensors. The model weights are not included.

After setting up the media helper, render and mix the original tutorial with these commands.

```sh
python3 Tools/Sample/speak.py
python3 Tools/Sample/mix.py
```

Check the results in build/sample before replacing any sample files. To render an isolated synthetic test plan from Tests/LongCut.swift, use the generated voices.json file with voice_cuts.py and check_cuts.py. Use only plans you created locally.

```sh
python3 Tools/Sample/voice_cuts.py "$FOLIO_TEST_ROOT/voices.json"
python3 Tools/Sample/check_cuts.py "$FOLIO_TEST_ROOT/voices.json"
```

The batch renderer writes one WAV per block and reuses existing blocks. The sample scripts use the am_michael and af_heart voices. Outputs can vary with the local model, package versions and processing hardware.
