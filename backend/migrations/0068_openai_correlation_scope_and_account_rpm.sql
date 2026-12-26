-- 保留已有请求设置，升级后继续按 Client Key 与账号隔离关联标识和缓存键
alter table runtime_settings
  drop constraint runtime_settings_openai_request_settings_ck,
  alter column openai_request_settings_json set default '{"requestCountry":{"mode":"default"},"correlationScope":"client_account","oauthGuardianReviewModel":true,"residency":null,"accountRoutingOverride":null}'::jsonb;

update runtime_settings
set openai_request_settings_json = openai_request_settings_json || '{"correlationScope":"client_account"}'::jsonb;

alter table runtime_settings
  add constraint runtime_settings_openai_request_settings_ck check (
    jsonb_typeof(openai_request_settings_json) = 'object'
    and openai_request_settings_json ?& array['requestCountry', 'correlationScope', 'oauthGuardianReviewModel', 'residency', 'accountRoutingOverride']
    and openai_request_settings_json - array['requestCountry', 'correlationScope', 'oauthGuardianReviewModel', 'residency', 'accountRoutingOverride'] = '{}'::jsonb
    and openai_request_settings_json->>'correlationScope' in ('client_account', 'client_key')
    and jsonb_typeof(openai_request_settings_json->'correlationScope') = 'string'
    and jsonb_typeof(openai_request_settings_json->'oauthGuardianReviewModel') = 'boolean'
    and jsonb_typeof(openai_request_settings_json->'residency') in ('null', 'string')
    and jsonb_typeof(openai_request_settings_json->'accountRoutingOverride') in ('null', 'string')
    and (
      openai_request_settings_json->'requestCountry' in ('{"mode":"default"}', '{"mode":"passthrough"}', '{"mode":"follow_location"}')
      or (
        (openai_request_settings_json->'requestCountry') ?& array['mode', 'country']
        and openai_request_settings_json->'requestCountry' = jsonb_build_object('mode', 'custom', 'country', openai_request_settings_json->'requestCountry'->>'country')
        and (openai_request_settings_json->'requestCountry'->>'country') collate "C" ~ '^[A-Z]{2}$'
        and jsonb_typeof(openai_request_settings_json->'requestCountry'->'country') = 'string'
      )
    )
  );

-- 未单独设置的账号继承全局 RPM，0 表示不限
alter table runtime_settings
  add column max_rpm_per_account bigint not null default 0
    check (max_rpm_per_account between 0 and 4294967295);

alter table provider_accounts
  add column rpm_limit bigint check (rpm_limit between 0 and 4294967295);
