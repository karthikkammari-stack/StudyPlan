# Ignite: all-ages and district review — November 1, 2026

Status: review preparation, not a certification of compliance. Current account, sync, online AI and voice flows have not been approved for an under-13 rollout.

CIPA primarily concerns covered schools/libraries and internet-safety requirements. It is not an app certification. COPPA can apply to child-directed services or collection with actual knowledge of a child under 13. Making Ignite available to everyone requires a deliberate age/consent design, appropriate direct notice and verifiable consent, data minimization, retention/deletion rules, security controls, and review of each provider's permitted use for children. School consent has a limited educational context; district approval is not a blanket substitute for parental consent. FERPA and district/vendor requirements also need district review when school records are involved.

Inventory to review: Apple/Google authentication; Firebase account IDs and synced plans; Canvas private feed credentials in Keychain; optional Cloudflare AI context; optional Apple on-device AI and speech recognition paths; notifications; account deletion and retained security markers; provider logs/backups. Do not describe all processing as local. Do not send Canvas credentials, tokens, or private feed URLs to online AI or support.

Canvas is restricted to HTTPS eanes.instructure.com/feeds/calendars/ and redirects are not followed. Real calendar retrieval is now checked before replacing a connection. Upcoming-only import is a date filter, not submission verification. Student-specific submission status requires district-approved API scopes and OAuth.

Before an all-ages release: agree on a supported under-13 path with district/qualified privacy counsel; implement and test required consent and access controls; update public policy/provider disclosures to actual behavior; complete an independent security/privacy review. No COPPA/CIPA compliance badge or guarantee is added to the app.

Official references:
- https://www.ftc.gov/business-guidance/resources/complying-coppa-frequently-asked-questions
- https://www.ftc.gov/legal-library/browse/rules/childrens-online-privacy-protection-rule-coppa
- https://www.fcc.gov/consumers/guides/childrens-internet-protection-act
