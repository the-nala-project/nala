-- DEV ONLY: Stripe SANDBOX price ids (account "Linkedin", test mode, created Nov 27, 2026). Placeholder prices:
-- Dossier 1 boat $29, 3-pack $69, Owner $3/month. Production gets its own live price ids (decision 71: prod starts empty).
UPDATE member.product SET stripe_price_id = 'price_1UgFbwEVQMCnjUgC7DMFpBW1' WHERE product = 'dossier_1';
UPDATE member.product SET stripe_price_id = 'price_1UgFcKEVQMCnjUgCpkx0FkZD' WHERE product = 'dossier_3';
UPDATE member.product SET stripe_price_id = 'price_1UgFcXEVQMCnjUgCOHiXzsWk' WHERE product = 'owner';
