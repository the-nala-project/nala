\i migrations/20261127000039_fitted_features.sql
SELECT count(*) AS features FROM ref.equipment_feature;
SELECT feature FROM ref.equipment_feature WHERE 'Repowered 2019 with a new Yanmar; Starlink; LiFePO4 bank; new standing rigging 2021; Lewmar electric primary winches; AIS and radar' ~* pattern;
