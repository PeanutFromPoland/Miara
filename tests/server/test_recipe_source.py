import unittest
from unittest.mock import patch

import httpx

from app import source


class RecipeSourceTests(unittest.TestCase):
    def test_complete_and_partial_pages_yield_only_link_metadata(self):
        pages = {
            "/robots.txt": "User-agent: *\nDisallow: /przepis/blocked\n",
            "/sitemap.xml": """
                <urlset>
                  <url><loc>https://aniagotuje.pl/przepis/complete</loc></url>
                  <url><loc>https://aniagotuje.pl/przepis/partial</loc></url>
                  <url><loc>https://aniagotuje.pl/przepis/hidden</loc></url>
                  <url><loc>https://aniagotuje.pl/przepis/blocked</loc></url>
                </urlset>
            """,
            "/przepis/complete": """
                <meta property="og:title" content="Complete sample">
                <script type="application/ld+json">{
                    "@type": "Recipe", "recipeIngredient": ["sample ingredient"],
                    "recipeInstructions": "sample instructions", "nutrition": {"calories": "100 kcal"}
                }</script>
            """,
            "/przepis/partial": """
                <title>Partial sample</title>
                <script type="application/ld+json">{"@type":"Recipe"}</script>
            """,
            "/przepis/hidden": """
                <meta name="robots" content="noindex">
                <script type="application/ld+json">{"@type":"Recipe"}</script>
            """,
        }

        def handle(request):
            return httpx.Response(200, text=pages[request.url.path])

        client = httpx.Client(transport=httpx.MockTransport(handle))
        with (
            patch.object(source.httpx, "Client", return_value=client),
            patch.object(source, "_throttle"),
            patch.object(source, "_sitemap_cache", None),
        ):
            response = source.discover_metadata({"vegetarian_only": True}, timeout=5)
        self.assertEqual([
            {"title": "Complete sample", "source": {"url": "https://aniagotuje.pl/przepis/complete"},
             "usage_status": "metadata_only"},
            {"title": "Partial sample", "source": {"url": "https://aniagotuje.pl/przepis/partial"},
             "usage_status": "metadata_only"},
        ], response["results"])
        self.assertIn("CRITERIA_UNVERIFIABLE", response["warnings"])
        self.assertIn("SOURCE_UNAVAILABLE", response["warnings"])

    def test_processing_requires_both_operator_enablement_and_candidate_permission(self):
        candidate = {"source": {"url": "https://aniagotuje.pl/przepis/sample"}, "usage_status": "licensed"}
        self.assertFalse(source.may_process_source_content(candidate, enabled=False))
        self.assertTrue(source.may_process_source_content(candidate, enabled=True))
        self.assertFalse(source.may_process_source_content({**candidate, "usage_status": "metadata_only"}, enabled=True))
        candidate["source"]["url"] = "https://example.org/przepis/sample"
        self.assertFalse(source.may_process_source_content(candidate, enabled=True))
