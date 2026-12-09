import AppKit
import SceneKit
import Metal

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let output = root.appendingPathComponent("design/qa")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let asset = try SCNScene(url: root.appendingPathComponent("assets/baseline/band.usdz"), options: nil)
let scene = SCNScene()
scene.background.contents = NSColor.clear
let rig = SCNNode(); scene.rootNode.addChildNode(rig)
let model = SCNNode()
for child in asset.rootNode.childNodes { model.addChildNode(child.clone()) }
rig.addChildNode(model)
func meshBounds(_ root: SCNNode, relativeTo space: SCNNode) -> (SCNVector3, SCNVector3) {
 var low = SCNVector3(Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude, Float.greatestFiniteMagnitude)
 var high = SCNVector3(-Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude)
 root.enumerateChildNodes { node, _ in
  guard let g = node.geometry else { return }
  let b = g.boundingBox
  for x in [b.min.x,b.max.x] { for y in [b.min.y,b.max.y] { for z in [b.min.z,b.max.z] {
   let p = node.convertPosition(SCNVector3(x,y,z),to:space)
   low = SCNVector3(min(low.x,p.x),min(low.y,p.y),min(low.z,p.z))
   high = SCNVector3(max(high.x,p.x),max(high.y,p.y),max(high.z,p.z))
  } } }
 }
 return (low,high)
}
let raw = meshBounds(model,relativeTo:rig)
print("Raw bounds: \(raw)")
if raw.1.z-raw.0.z > raw.1.y-raw.0.y { model.eulerAngles.x = .pi/2 }
let b = meshBounds(model,relativeTo:rig)
let scale: CGFloat = 2.1/(b.1.y-b.0.y)
model.scale = SCNVector3(scale,scale,scale)
model.position = SCNVector3(-(b.0.x+b.1.x)*0.5*scale,-(b.0.y+b.1.y)*0.5*scale,-(b.0.z+b.1.z)*0.5*scale)
print("Normalized bounds: \(meshBounds(model,relativeTo:rig))")
var count=0
model.enumerateChildNodes { n,_ in
 if let g=n.geometry { count += 1; print("Geometry \(n.name ?? "unnamed") sources=\(g.sources.map {$0.vectorCount}) materials=\(g.materials.map {$0.name ?? "unnamed"})") }
}
assert(count >= 5)
model.enumerateChildNodes { n,_ in for m in n.geometry?.materials ?? [] { print("MAT",m.name ?? "",m.lightingModel.rawValue, String(describing:m.diffuse.contents), String(describing:m.emission.contents), String(describing:m.metalness.contents),String(describing:m.roughness.contents)) } }
let camera=SCNNode();camera.camera=SCNCamera();camera.camera!.usesOrthographicProjection=true;camera.camera!.orthographicScale=1.35;camera.camera!.wantsHDR=true;camera.camera!.exposureOffset = -2.0;camera.camera!.zNear=0.01;camera.camera!.zFar=30;camera.position=SCNVector3(0,0,6);scene.rootNode.addChildNode(camera)
let ambient=SCNNode();ambient.light=SCNLight();ambient.light!.type = .ambient;ambient.light!.intensity=120;ambient.light!.color=NSColor(white:0.94,alpha:1);scene.rootNode.addChildNode(ambient)
for (p,intensity) in [(SCNVector3(-3,3,4),500.0),(SCNVector3(3,-1,3),180.0),(SCNVector3(1,3,-2),300.0)] {
 let n=SCNNode();n.light=SCNLight();n.light!.type = .omni;n.light!.intensity=CGFloat(intensity);n.position=p;scene.rootNode.addChildNode(n)
}
let renderer=SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil);renderer.scene=scene;renderer.pointOfView=camera
let resting=SCNVector3(0.18,0.82,-0.28)
for (i,t) in [CGFloat(0),CGFloat(0.18),CGFloat(0.4),CGFloat(1)].enumerated() {
 let e=1-pow(1-t,3)
 rig.eulerAngles=SCNVector3(resting.x-0.26*(1-e),resting.y-CGFloat.pi*2*(1-e),resting.z+0.12*(1-e))
 let s=CGFloat(0.94)+0.06*e;rig.scale=SCNVector3(s,s,s)
 let image=renderer.snapshot(atTime:Double(t)*1.05,with:CGSize(width:600,height:600),antialiasingMode:.multisampling4X)
 let bitmap=NSBitmapImageRep(data:image.tiffRepresentation!)!
 try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("band-scenekit-\(i).png"))
}
print("SCENEKIT_RENDER_OK")
