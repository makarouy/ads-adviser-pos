# Ads Adviser POS 11.5

- `public/` : វេបសាយ។ នេះជា folder តែមួយគត់ដែលត្រូវដាក់លើ hosting
- `supabase/` : database (`schema.sql`) និងមុខងារ PayWay
- `docs/` : ការណែនាំ

កុំដាក់ពាក្យសម្ងាត់, secret key, bot token ឬទិន្នន័យអតិថិជនក្នុង repository នេះ។
`public/config.js` មានតែ publishable key ដែលប្រើក្នុង browser បាន។

## ដាក់កំណែថ្មី

1. កូដថ្មីចូល GitHub (branch `main`)។
2. ក្នុង cPanel បើក **Git Version Control > Manage > Pull or Deploy**។
3. ចុច **Update from Remote** រួចចុច **Deploy HEAD Commit**។

`.cpanel.yml` ចម្លងតែ `public/` ទៅ `pos.adsadviser.com`។ បើ `supabase/schema.sql` ប្តូរ ត្រូវដំឡើង database មុនវេបសាយ។
