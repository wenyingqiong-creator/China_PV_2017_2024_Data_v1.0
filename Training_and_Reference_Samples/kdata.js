// ============================================================
// Global Photovoltaics Inventory
// Kruitwagen et al. (2021)
// China subset
// ============================================================

// 1. 读取 GEE Community Catalog 中的全球 PV 数据
var pv = ee.FeatureCollection(
  'projects/sat-io/open-datasets/global_photovoltaic/predicted_set'
);

// 2. 中国国界
var china = ee.FeatureCollection('FAO/GAUL/2015/level0')
  .filter(ee.Filter.eq('ADM0_NAME', 'China'));

var chinaGeom = china.geometry();

// 3. 筛选中国境内的 PV polygons
var pvChina = pv.filterBounds(chinaGeom);

// 4. 查看数量
print('Global PV:', pv.size());
print('China PV:', pvChina.size());

// 5. 地图显示
Map.centerObject(china, 4);
Map.addLayer(china, {}, 'China');
Map.addLayer(pvChina, {color: 'red'}, 'China PV');

// 6. 导出中国数据
Export.table.toDrive({
  collection: pvChina,
  description: 'Global_PV_Inventory_China_2018',
  folder: 'GIPV_China',
  fileNamePrefix: 'GIPV_China_2018',
  fileFormat: 'GeoJSON'
});