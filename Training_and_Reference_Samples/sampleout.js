// ============= 0. 设置研究区域 =============
var geometry = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/JL/JL_shp'); 
Map.centerObject(geometry, 6); // 内蒙古面积大，缩放级别调小一点以便全局查看

// ============= 1. 加载并清理原始点数据样本 =============
var points = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/balanced_60000_points')
                 .map(function(f){
                     // 【关键修复】从原始数据中删除导致报错的复杂几何属性
                     return f.set('longitude_latitude', null); 
                 });
print('清理后的原始点数据（前10）', points.limit(10));

// ============= 2. 设置 landcover =============
var gcps = points.map(function(f){
  return f.set('landcover', f.get('class'));  // 使用已有 0/1
});

// ============= 3. 分离并合并样本 =============
// 1) 提取所有 class=1 (PV) 点
var pvSample = gcps.filter(ee.Filter.eq('landcover', 1));

// 2) 提取并处理新增的 CSV 点：class=0，并清理干扰字段
var newZero = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/points_with_lonlat1')
                 .map(function(f){
                     // 【关键修复】删除导致报错的复杂几何属性，并设置 landcover
                     return f.set('landcover', 0)
                             .set('longitude_latitude', null); 
                 });

// 3) 提取所有清理后的原始 class=0 点
var originalZero = gcps.filter(ee.Filter.eq('landcover', 0));

// 4) 合并清理后的新增 0 类点和原始 0 类点 -> 得到干净的 0 类样本
var zeroSample = newZero.merge(originalZero);

print('1类 (PV) 样本总数:', pvSample.size());
print('0类 (非PV) 样本总数:', zeroSample.size());


// ============= 4. 导出 0 和 1 样本 (SHP 格式) =============

// 导出 1 类样本 (PV) 到 Google Drive (SHP格式)
Export.table.toDrive({
  collection: pvSample, // 这里的 pvSample 已经干净了，不含导致报错的复杂属性
  description: 'Export_PV_Sample_Class1_Clean', // 任务名称
  folder: 'GEE_Sample_Export',            // Google Drive 里的文件夹名称
  fileNamePrefix: 'PV_Sample_Class1_Clean',     // 导出的文件名
  fileFormat: 'SHP'                       // 导出为 Shapefile 格式
});

// 导出 0 类样本 (非PV) 到 Google Drive (SHP格式)
Export.table.toDrive({
  collection: zeroSample, // 这里的 zeroSample 已经干净了
  description: 'Export_NonPV_Sample_Class0_Clean', 
  folder: 'GEE_Sample_Export',
  fileNamePrefix: 'NonPV_Sample_Class0_Clean', 
  fileFormat: 'SHP'                       // 导出为 Shapefile 格式
});
小建议：
如果你希望在 ArcGIS 的属性表中仍然保留经纬度数值信息作为普通的数字字段，可以在清理字段前添加我在上上一个回答中提供的坐标提取代码：

// 如果需要保留经纬度属性，可以在清理前添加此映射
var addLonLatToFeature = function(feature) {
  var coords = feature.geometry().coordinates();
  return feature.set('lon', coords.get(0)).set('lat', coords.get(1));
};

// 例如，应用到原始点数据
var points = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/balanced_60000_points')
                 .map(addLonLatToFeature) // 1. 提取并添加 lon, lat 属性
                 .map(function(f){
                     // 2. 删除复杂几何属性
                     return f.set('longitude_latitude', null); 
                 });