# frozen_string_literal: true

module LocaleKit
  # Default ISO 3166-1 alpha-2 country code → primary language Symbol map
  # for the geo detection step; each multilingual country gets one primary
  # language.  Override via Configuration#country_language_map, e.g.
  # <tt>LocaleKit::COUNTRY_LANGUAGES.merge('BE' => :fr)</tt>.
  COUNTRY_LANGUAGES = {
    # EU + EEA
    'AT' => :de, 'BE' => :nl, 'BG' => :bg, 'CH' => :de, 'CY' => :el,
    'CZ' => :cs, 'DE' => :de, 'DK' => :da, 'EE' => :et, 'ES' => :es,
    'FI' => :fi, 'FR' => :fr, 'GB' => :en, 'GR' => :el, 'HR' => :hr,
    'HU' => :hu, 'IE' => :en, 'IS' => :is, 'IT' => :it, 'LI' => :de,
    'LT' => :lt, 'LU' => :fr, 'LV' => :lv, 'MT' => :mt, 'NL' => :nl,
    'NO' => :no, 'PL' => :pl, 'PT' => :pt, 'RO' => :ro, 'SE' => :sv,
    'SI' => :sl, 'SK' => :sk, 'UK' => :en,
    # Americas
    'US' => :en, 'CA' => :en, 'MX' => :es, 'BR' => :pt, 'AR' => :es,
    'CL' => :es, 'CO' => :es, 'PE' => :es, 'VE' => :es, 'UY' => :es,
    # Asia and Pacific
    'JP' => :ja, 'CN' => :zh, 'TW' => :zh, 'HK' => :zh, 'KR' => :ko,
    'IN' => :en, 'ID' => :id, 'MY' => :ms, 'PH' => :en, 'SG' => :en,
    'TH' => :th, 'VN' => :vi, 'AU' => :en, 'NZ' => :en,
    # Middle East and Africa
    'IL' => :he, 'SA' => :ar, 'AE' => :ar, 'EG' => :ar, 'TR' => :tr,
    'ZA' => :en, 'NG' => :en, 'KE' => :en, 'MA' => :ar,
    # Other
    'RU' => :ru, 'UA' => :uk, 'BY' => :be
  }.freeze
end
