# Ads Adviser POS: សង្ខេបគម្រោង

កំណែ 11.7, 22/12/2026

## ស្ថានភាព
- រួច៖ វេបសាយ (PWA), កម្មវិធី Windows, ទំព័រសាកល្បងក្នុង Claude
- មិនទាន់៖ ភ្ជាប់ Supabase, Netlify និង Telegram ពិត, សាកលើ Windows ពិត, កម្មវិធី Mac (រង់ចាំម្ចាស់អនុញ្ញាតចុះហត្ថលេខា)
- ថ្មីក្នុង 11.7៖ ថ្ងៃទទួលសេវាពីអតិថិជន (jobs.details.recv; rcF, rcOk, rcTxt)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.6៖ Theme adstools ជា Theme ដើម (PAL.tools និង TLS ក្នុង theme.js; tlSide, tlDash; ផ្ទាំងសង្ខេបថ្មីប្រើតែពេលជ្រើស Theme នេះ)
- ថ្មីក្នុង 11.5៖ រូបផេក (table page_photos តាម customer_id + ឈ្មោះផេក, rpc set_page_photos ប្តូរទាំងអស់ក្នុងពេលតែមួយ ការប្តូរឈ្មោះផេករក្សារូប; cpRow, cpSave, key រូប g:id|ឈ្មោះ), រូបអ្នកណែនាំ (photos.ref_id, set_photo kind ref, key r:id)
- ថ្មីក្នុង 11.4៖ តំណទំនាក់ទំនងច្រើន (customers.info.links; info.link = តំណទី 1 សម្រាប់ទិន្នន័យចាស់; CLK, clUrl, clOf, clBtns)។ មិនប្តូរ database ទេ
- ថ្មីក្នុង 11.3៖ ភ្ញៀវសួរតម្លៃ (table leads, VIEW.lead, openLd, ldSell; counts().leads; trigger lead_fix, lead_lost លើ leads, lead_quote លើ quotes, lead_sold លើ jobs; សារ pr6 ក្នុងសារស្រាប់; app.daily ផ្ញើ Telegram)
- ថ្មីក្នុង 11.2៖ Backup ស្វ័យប្រវត្តិ៖ pg_cron ads-adviser-backup → app.backup_start (សំបុត្រប្រើម្តង 10 នាទី) → public/backup.php → rpc backup_part, backup_done; តារាង backup_log; ស្តារដោយ supabase/restore.sql (សាកពេញលេញក្នុង database សាកល្បង)
- ថ្មីក្នុង 11.1៖ រូប Profile (table photos, rpc set_photo; ava(ឈ្មោះ, "c:id" ឬ "p:id") បង្ហាញរូប, phBtn សម្រាប់ដាក់រូប)
- ថ្មីក្នុង 11.0៖ ប្រអប់ថ្ងៃខែដូចគ្នាគ្រប់ទំព័រ (S.dr/S.ym រួមគ្នា, S.sm និង S.ch ដោយឡែក; drBtn, drBar), input ថ្ងៃ/ខែ ប្រើប្រតិទិនដូចគ្នា (#dpk)
- ថ្មីក្នុង 10.9៖ ជ្រើស Agency ពេលលក់ ថ្លៃដើមបំពេញតាមក្រោយ (rpc sell, set_partner_costs, pending_costs; របាយការណ៍ Agency ក្នុង VIEW.stm), ផេករបស់អតិថិជន (customers.info), លក្ខខណ្ឌតាមសេវា (TPL, termsOf, invoices.terms, quotes.terms, rpc set_invoice_terms, prefs.tpl), លេខការងារ ADS0001 (app.job_code)
- ថ្មីក្នុង 10.8៖ ផេកទិញពី Partner (partners.page_rate, stock_costs.partner_id និង pay_id, openStock និង pgPv ក្នុង extra.js, rpc pay_partner ទទួល pages)
- ថ្មីក្នុង 10.7៖ ម៉ឺនុយទម្លាក់លើគណនី (meMenu)
- ថ្មីក្នុង 10.6៖ PayWay ពេញលេញ (QR រៀល, បង់តាមតំណ trkPay, សងប្រាក់វិញ pwRefund, payway_refunds, rpc payway_link, payway_refund_new និង payway_refund_end)
- ថ្មីក្នុង 10.5៖ ABA PayWay (pwOn, openPw, pwPanel, supabase/functions/payway, payway_tx, rpc payway_new និង payway_settle)
- ថ្មីក្នុង 10.4៖ Flow មានលេខ (flowS, dayFlow), ម៉ឺនុយជាក្រុម (NAVG, navHtml), របៀបប្រើ (HOW, openHow), កំណត់កម្រៃ 3 ជំហាន (cmStep, cmSum)
- ថ្មីក្នុង 10.3៖ បិទបញ្ជី ម៉ឺនុយតែមួយ (close, chis, stm; clTabs) និងតម្រង (S.ch), កម្រៃតាមសេវា (comm_rates, openComm, svPick, rule.m = shop ឬ svc)
- ថ្មីក្នុង 10.2៖ សងប្រាក់វិញ (rpc refund_payment, payments.amount ដក, payments.note), ត្រៀមប្រើ (goPanel), បញ្ជីវែងបង្ហាញម្តង 100 (tFilter)
- ថ្មីក្នុង 10.0 និង 10.1៖ Profile បុគ្គលិក និងប្រាក់ខែ (VIEW.team, pfBody, staff_info, staff_pay), កម្រៃតាមសេវា (ruleAmt), បរិយាយក្នុងការបញ្ជាទិញ (details.desc, dsc, dsLines), Partner និងថ្លៃដើមសេវា (VIEW.prt, partners, svc_costs, partner_pay), អ្នកណែនាំ (VIEW.ref, referrers, ref_terms, ref_pay, ref_items), Profile អតិថិជន (cuTab), បិទបញ្ជីតាមថ្ងៃកំណត់ (per = range)។ 9.9៖ របាយការណ៍ភ្ញៀវមកពីផេកណា (srcPage)។ 9.8៖ «លក់» នៅក្នុងម៉ឺនុយដដែល។ 9.6៖ សៀវភៅសេវា (VIEW.guide), សារស្រាប់ (VIEW.reply, lists.kind = reply), អតិថិជនលម្អិត (customers.info), ទំព័រតាមដាន (VIEW.biz) និងតារាង bills។ 9.5៖ ផ្ទាំងជ្រើសអតិថិជន (nbPick, nbList)។ 9.4៖ មើលឯកសារផ្ទាល់ (PV, pvDraw ក្នុង extra.js)។ 9.3៖ បង្កើតសេវា (openSvc, lists.opts), ទំព័រ ផ្តល់សេវា (VIEW.sv), settings.prefs, អ្នកប្រើ (openUser)។ 9.2៖ popup ទាំងអស់រៀបដោយ openDlg និង tidyForm ចុងក្រោយ extra.js; Excel ពិត (dl, zip)។ 9.1៖ ទំព័រ ដោះស្រាយបញ្ហា (VIEW.fix, openFix ក្នុង extra.js) ប្រើតារាង jobs ដដែល (grp fix) SQL មិនប្តូរ
- ថ្មីក្នុង 9.0៖ ម៉ឺនុយរៀបចំថ្មី, ប៊ូតុង + បង្កើតថ្មី, ផ្ទាំងសង្ខេបមាន ត្រូវធ្វើ, បញ្ជីខ្លីលើទូរស័ព្ទ, ទំព័រការងារ និងអតិថិជនថ្មី
- ថ្មីក្នុង 8.3៖ ផ្ទាំងបូសថ្មី (openBoost), ទំព័របូសផេករៀបចំថ្មី, ថ្លៃសេវាប្រចាំខែ (subs) ដាច់ពីប្រាក់បូស, របាយការណ៍ចំណាយចេញម្តងៗ។ SQL បន្ថែមសេវា សេវាបូសប្រចាំខែ
- ថ្មីក្នុង 8.1៖ បូសប្រចាំខែតាមអតិថិជន (boost_reports.customer_id និង job_id, customers.boost_pay), A4 និងសម្រង់តម្លៃរូបរាងដូចវិក្កយបត្ររចនា
- ថ្មីក្នុង 8.0៖ វិក្កយបត្ររចនា (JPG/PDF), របាយការណ៍បូសផេក, លេខវិក្កយបត្រតាមថ្ងៃ, ហត្ថលេខា, Backup, ភ្លេចពាក្យសម្ងាត់
- ថ្មីក្នុង 7.1៖ VAT តាមទំនិញនីមួយៗ, តំណតាមដានការងារសម្រាប់អតិថិជន
- ព័ត៌មានត្រូវបំពេញ៖ តម្លៃសេវា 20, អាសយដ្ឋាន, ទូរស័ព្ទ, TIN, KHQR, អត្រាប្តូរប្រាក់ពិត, បញ្ជីបុគ្គលិក

## File ណាធ្វើអ្វី
| File | តួនាទី |
|---|---|
| schema.sql | Database, សិទ្ធិ និងច្បាប់ទាំងអស់។ Run ម្តងទៀតបាន ដោយមិនបាត់ទិន្នន័យ |
| app.js | អេក្រង់ និងមុខងារទាំងអស់ (អក្សរដើមជាខ្មែរ) |
| lang.js | ពាក្យ English។ អក្សរថ្មីក្នុង app.js ត្រូវបន្ថែមនៅទីនេះ |
| theme.js | Palette និងការគណនាពណ៌ |
| extra.js | របាយការណ៍បូសផេក, Backup និងពាក្យសម្ងាត់ (ដំណើរការក្រោយ app.js) |
| style.css | រូបរាង។ ប្រើ var(--...) កុំដាក់កូដពណ៌ផ្ទាល់ |
| demo.js | ទិន្នន័យគំរូ ជំនួស Supabase ក្នុង browser។ កែ schema.sql ត្រូវកែនៅទីនេះដែរ |
| boot.js, index.html | បើកកម្មវិធី |
| README.md | ការណែនាំដំឡើង |

## ច្បាប់មិនត្រូវបំបែក
- បុគ្គលិកមិនឃើញចំណេញ ចំណាយ និងថ្លៃដើម។ ច្បាប់នេះនៅក្នុង database មិនមែនតែលើអេក្រង់ទេ។
- ផេកមួយលក់បានតែម្តង។ ចុចលក់ពីរដង មិនបង្កើតវិក្កយបត្រស្ទួន។
- ប្រើតែ Publishable key។ កុំដាក់ secret key, bot token ឬពាក្យសម្ងាត់ក្នុង files ឬ chat។
- `price` មិនរួម VAT។ ប្រាក់ត្រូវបង់ = `price + vat`។ VAT មិនរាប់ជាចំណូល ចំណេញ ឬកម្រៃជើងសារ។
- function `track` ជា function តែមួយគត់ដែលហៅបានដោយមិនចូលគណនី។ កុំបន្ថែមតម្លៃ ថ្លៃដើម ថវិកា កំណត់ចំណាំ ទំនាក់ទំនង ឬឈ្មោះបុគ្គលិកទៅក្នុងវា។
- ថវិកាបូសផេករាប់ជាចំណាយលើការងារ។ កម្រៃជើងសារគិតតែការងារបង់គ្រប់។
