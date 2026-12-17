import unittest
from unittest.mock import patch

import httpx
from pydantic import ValidationError

from app import ai
from app.config import Settings


class AIAdapterTests(unittest.TestCase):
    def test_uses_the_configured_provider_and_never_switches_after_timeout(self):
        for provider, base_url in (("lm_studio", "http://127.0.0.1:1234/v1"), ("openai", "https://api.openai.com/v1")):
            with self.subTest(provider=provider):
                selected = Settings(
                    jwt_secret="test-key-for-synthetic-ai-settings-only",
                    ai_provider=provider, ai_base_url=base_url, ai_model="test-model",
                    ai_api_key="fixture" if provider == "openai" else None,
                )
                with (
                    patch.object(ai, "get_settings", return_value=selected),
                    patch.object(ai.httpx, "post", side_effect=httpx.ReadTimeout("fixture")) as request,
                ):
                    with self.assertRaises(ai.ModelUnavailable):
                        ai.extract_recipe("Synthetic fixture.", "Fixture", timeout_seconds=2)
                request.assert_called_once()
                args, kwargs = request.call_args
                self.assertEqual((base_url + "/chat/completions",), args)
                self.assertEqual("test-model", kwargs["json"]["model"])
                self.assertEqual(2, kwargs["timeout"].read)

    def test_fallback_has_no_guessed_values(self):
        output = ai.fallback_recipe_template("Fixture")
        self.assertEqual("fallback_template", output["model_status"])
        self.assertIsNone(output["ingredients"])
        self.assertIsNone(output["servings"])
        self.assertIsNone(output["total_mass_g"])
        self.assertNotIn("kcal", output)
        self.assertTrue(output["missing"])

    def test_openai_rejects_configuration_without_key(self):
        with self.assertRaises(ValidationError):
            Settings(jwt_secret="test-key-for-synthetic-ai-settings-only", ai_provider="openai",
                     ai_base_url="https://api.openai.com/v1", ai_model="fixture", ai_api_key=None)
