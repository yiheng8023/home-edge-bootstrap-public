"""Reviewed service boundaries for the host. Preferences cannot add endpoints."""
from dataclasses import dataclass
from typing import Tuple


@dataclass(frozen=True)
class Profile:
    title: str
    hosts: Tuple[str, ...]
    suffix: bool = False
    examples: Tuple[str, ...] = ()
    shared: Tuple[str, ...] = ()


# Preserve the exact order of previously managed blocks, including for restore.
PROFILES = {
    'openai': Profile('ChatGPT / OpenAI',
                      ('chatgpt.com', 'openai.com', 'oaistatic.com', 'oaiusercontent.com', 'oaistatsig.com'),
                      suffix=True, examples=('auth.openai.com', 'api.openai.com')),
    'anthropic': Profile('Claude / Anthropic',
                         ('claude.ai', 'anthropic.com', 'claude.com', 'claudeusercontent.com'),
                         suffix=True, examples=('api.anthropic.com', 'platform.claude.com', 'assets.claude.ai',
                                                'bridge.claudeusercontent.com')),
    'gemini': Profile('Gemini', ('gemini.google.com', 'geminiweb-pa.clients6.google.com', 'gemini.gstatic.com',
                                 'bard.google.com', 'aistudio.google.com', 'generativelanguage.googleapis.com')),
    'antigravity': Profile('Antigravity',
                           ('oauth2.googleapis.com', 'daily-cloudcode-pa.googleapis.com',
                            'cloudcode-pa.googleapis.com', 'aicode.googleapis.com', 'www.googleapis.com',
                            'businessaicode.googleapis.com', 'jetski-webchannel.googleapis.com'),
                           shared=('oauth2.googleapis.com', 'www.googleapis.com')),
}

# An explicit preference is required when no independent regional catalog
# exists. Never infer a product's availability from another product's list.
EXPLICIT_ONLY = ('antigravity',)
