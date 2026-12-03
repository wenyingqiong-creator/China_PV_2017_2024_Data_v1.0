// ****************************************************
// Supervised Classification: PV vs Other
// CSV 点样本 class = 0 或 1
// /总体设置40000个点 + 分类器评估 + 导出独立验证集
// ****************************************************

// ============= 0. 设置研究区域 =============
var geometry = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/AH/AH_shp');
Map.centerObject(geometry, 10);

// ============= 1. 加载 CSV 点样本 =============
var points = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/all_points/AH_all_points_balanced_exact');
print('原始点数据', points.limit(10));

// ============= 2. 设置 landcover =============
var gcps = points.map(function(f){
  return f.set('landcover', f.get('class'));  // 使用已有 0/1
});

// ============= 3. 使用全部样本点 + 自动抽样保护 =============
// 1) 所有 class=1 (PV)
var pvSample = gcps.filter(ee.Filter.eq('landcover', 1));

// 2) 新增 CSV 点：class=0
var newZero = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/points_with_lonlat1')
                 .map(function(f){return f.set('landcover', 0);});

// 3) 所有原始 class=0 点
var originalZero = gcps.filter(ee.Filter.eq('landcover', 0));

// 4) 合并新增 0 类点和原始 0 类点
var zeroSample = newZero.merge(originalZero);

// 5) 合并所有样本
var sampledGCPS = pvSample.merge(zeroSample);
var totalCount = sampledGCPS.size();
print('合并后的样本总数（服务器端）:', totalCount);
print('类别分布:', sampledGCPS.aggregate_histogram('landcover'));

// ============= 自动抽样机制 =============
var maxSafePoints = 40000; // 可调整安全上限
var ratio = ee.Number(maxSafePoints).divide(totalCount);

var sampledLimited = ee.Algorithms.If(
  totalCount.gt(maxSafePoints),
  sampledGCPS.randomColumn('rand', 42).filter(ee.Filter.lt('rand', ratio)),
  sampledGCPS
);

sampledGCPS = ee.FeatureCollection(sampledLimited);
print('实际用于训练的样本数:', sampledGCPS.size());

// ============= 4. Sentinel-2 合成影像 (可视化) =============
var year = 2024;
var startDate = ee.Date.fromYMD(year,1,1);
var endDate   = startDate.advance(1,'year');

// ============= 5. 加载 Satellite Embedding =============
var embeddings = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL')
  .filterDate(startDate,endDate)
  .filterBounds(geometry);

var embeddingsImage = embeddings.mosaic();

// ============= 6. 采样并拆分训练/验证集 (⚠️已修复核心暗坑) =============
var samples = embeddingsImage.sampleRegions({
  collection: sampledGCPS,
  properties: ['landcover'],
  scale: 10,
  geometries: true // 【关键修改】：必须设置为 true，否则验证点没有经纬度坐标！
});

// 拆分 70% 训练集 + 30% 验证集
var withRandom = samples.randomColumn('rand', 42);
var trainingSet = withRandom.filter(ee.Filter.lt('rand', 0.7));
var validationSet = withRandom.filter(ee.Filter.gte('rand', 0.7));
print('Training size:', trainingSet.size());
print('Validation size:', validationSet.size());

var trainCount = trainingSet.aggregate_histogram('landcover');
var validCount = validationSet.aggregate_histogram('landcover');
print('各类训练样本数量', trainCount);
print('各类验证样本数量', validCount);

// ============= 7. 训练分类器 =============
var classifier = ee.Classifier.smileRandomForest({
  numberOfTrees: 300,
  seed: 42
}).train({
  features: trainingSet,
  classProperty: 'landcover',
  inputProperties: embeddingsImage.bandNames()
});

// ============= 8. 评估分类器准确性 =============
var validated = validationSet.classify(classifier);
var cm = validated.errorMatrix('landcover', 'classification');
print('Confusion Matrix:', cm);
print('Overall Accuracy (OA):', cm.accuracy());
print('Kappa:', cm.kappa());

// 二分类指标
var cmArray = ee.Array(cm.array());
var TN = cmArray.get([0,0]);
var FP = cmArray.get([0,1]);
var FN = cmArray.get([1,0]);
var TP = cmArray.get([1,1]);

var precision = TP.divide(TP.add(FP));
var recall = TP.divide(TP.add(FN));
var f1 = precision.multiply(recall).multiply(2).divide(precision.add(recall));

print('Precision:', precision);
print('Recall:', recall);
print('F1-score:', f1);

// ============= 9. 分类与可视化 =============
var classified = embeddingsImage.classify(classifier);
var palette = ['gray','yellow'];

Map.addLayer(classified.clip(geometry),
  {min:0, max:1, palette:palette},
  'PV vs Other');

var pvMask = classified.eq(1).selfMask();
Map.addLayer(pvMask.clip(geometry),
  {min:0, max:1, palette:['yellow']},
  'PV Class');

// ============= 10. 导出分类图像到 Google Drive =============
Export.image.toDrive({
  image: classified.clip(geometry),
  description: 'PV_Classification_ExportAH2024',
  folder: 'GEE_Exports_0709',
  fileNamePrefix: 'pv_vs_other_AH2024',
  region: geometry,
  scale: 10,
  maxPixels: 1e13,
  fileFormat: 'GeoTIFF'
});

// ============= 11. 导出该省的 30% 验证点 (用于本地 MATLAB 后处理精度核算) =============
// 提取经纬度和真实标签，格式化为干净的表格
var valForExport = validationSet.map(function(feature) {
  var coords = feature.geometry().coordinates(); // 提取几何坐标
  return ee.Feature(null, {
    'Province': 'AH',             // 省份缩写
    'Longitude': coords.get(0),   // 经度
    'Latitude': coords.get(1),    // 纬度
    'Actual_Label': feature.get('landcover') // 真实标签 (Ground Truth)
  });
});

// 导出为 CSV 文件到 Google Drive
Export.table.toDrive({
  collection: valForExport,
  description: 'ValPoints_AH_2024',       // 导出任务描述
  folder: 'GEE_Exports_Points',           // 保存的 Drive 文件夹名称（会自动创建）
  fileNamePrefix: 'ValPoints_AH_2024',    // 文件名
  fileFormat: 'CSV',
  selectors: ['Province', 'Longitude', 'Latitude', 'Actual_Label'] // 严格限制只导出这4列
});