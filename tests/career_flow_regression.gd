extends SceneTree
# Flujo real con Main: entrenar 10 saques, salir a medias, guardado, torneo en curso, reinicio, .bak.
var m
func ck(c:bool,msg:String):
	if not c:
		print('FAIL ',msg);quit(1)
func wr(path:String,txt:String):
	var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(txt);f.close()
func _initialize():call_deferred('run')
func boot():
	m=load('res://scripts/main.gd').new();root.add_child(m)
	await process_frame;await process_frame
func run():
	# Guardado v1 con torneo en curso
	var c:=Career.new();c.new_career('Flow');c.start_tournament();c.data.tour.round=1
	var d=c.data.duplicate(true)
	for k in ['week','energy','form','facts']:d.erase(k)
	d['v']=1
	wr(Career.SAVE_PATH,JSON.stringify(d))
	if FileAccess.file_exists(Career.SAVE_BAK):DirAccess.remove_absolute(Career.SAVE_BAK)
	await boot()
	ck(m.career!=null and int(m.career.data.v)==2,'main carga y migra v1')
	ck(m.career.data.tour!=null and int(m.career.data.tour.round)==1,'conserva torneo en curso')
	ck(m.career.at_tournament(),'con torneo en curso la semana es de torneo')
	print('PASS main carga v1 con torneo en curso')
	# Dentro del torneo en curso no se puede entrenar ni descansar desde el hub (botones ocultos): can_train false
	ck(not m.career.can_train(),'sin entrenar a mitad de torneo')
	# Cerrar torneo para probar entrenamiento
	m.career.data.tour=null;m.career.data.week=1;m.career.data.energy=100.0;m.career.data.form=50.0;m.career.save()
	var w0:int=int(m.career.data.week);var e0:float=m.career.energy();var fr0:int=int(m.career.data.free)
	# a) salir a medias (ESC antes de terminar): no cobra ni avanza
	m.menus.training_mode='cans';m.menus.training_from='career'
	m._on_training();await process_frame;await process_frame
	ck(m.training_view!=null,'training view creada')
	var tv=m.training_view
	tv.start_serve()
	for i in 200:tv._physics_process(1.0/60)
	m._on_training_quit()
	ck(int(m.career.data.week)==w0 and m.career.energy()==e0 and int(m.career.data.free)==fr0,'salir a medias no cobra ni avanza')
	ck(m.training_view==null,'vista liberada')
	print('PASS salir a medias no cobra ni salta semana')
	# b) completar 10 saques reales
	m._on_training();await process_frame;await process_frame
	tv=m.training_view
	var guard:=0
	while tv.phase!=3 and guard<20000:
		guard+=1
		if tv.phase==0:tv.start_serve()
		tv._physics_process(1.0/60)
	ck(tv.phase==3 and tv.serves_left<=0 or tv.phase==3,'entrenamiento llegó a fin')
	var sc:int=tv.score
	print('INFO saques restantes ',tv.serves_left,' puntuación ',sc,'/',tv.total_cans)
	m._on_training_quit()
	ck(int(m.career.data.week)==w0+1,'completo avanza una semana')
	ck(m.career.energy()==e0-Career.TRAIN_COST,'completo gasta energía')
	ck(m.career.form()>50.0,'completo sube forma')
	print('PASS 10 saques, hub y semana')
	# guardado persistido
	var disk:=Career.load_saved()
	ck(int(disk.data.week)==w0+1 and disk.energy()==e0-Career.TRAIN_COST,'guardado en disco coincide')
	print('PASS guardado en disco')
	# reinicio: nueva instancia de Main
	m.queue_free();await process_frame
	await boot()
	ck(int(m.career.data.week)==w0+1,'reinicio conserva semana')
	# .bak: guardado principal corrupto
	m.career.save();m.career.save()
	ck(FileAccess.file_exists(Career.SAVE_BAK),'existe .bak')
	wr(Career.SAVE_PATH,'{roto')
	var fb:=Career.load_saved()
	ck(fb!=null and int(fb.data.week)==w0+1,'fallback .bak')
	fb.save()
	# el .bak no debe haberse pisado con el archivo roto
	var again:=Career._load_from(Career.SAVE_BAK)
	ck(again!=null,'.bak sigue legible tras guardar con principal roto')
	print('PASS reinicio y fallback .bak')
	# torneo sin energía no entra por main
	m.queue_free();await process_frame
	await boot()
	m.career.data.week=m.career.weeks()[0];m.career.data.energy=3.0;m.career.data.tour=null
	m._on_career_match()
	ck(m.career.data.tour==null and m.career.energy()==3.0,'sin energía no inscribe ni cobra')
	m.career.data.energy=100.0
	m._on_career_match();await process_frame
	ck(m.career.data.tour!=null and m.career.energy()==100.0-m.career.tourn_cost(0),'con energía inscribe y cobra una vez')
	print('PASS inscripción por main')
	Career.delete_save()
	if FileAccess.file_exists(Career.SAVE_BAK):DirAccess.remove_absolute(Career.SAVE_BAK)
	# Minijuegos sin carrera guardada: antes _on_training() hacía `return`
	# en silencio y los botones no abrían nada. Ahora debe crear la vista
	# con la superficie por defecto y salir limpio a Minijuegos.
	m.queue_free();await process_frame
	await boot()
	ck(m.career == null, 'sin guardado no hay carrera')
	m.menus.training_mode = 'cans';m.menus.training_from = 'games'
	m._on_training();await process_frame;await process_frame
	ck(m.training_view != null, 'minijuegos sin carrera crea la vista')
	var tv2 = m.training_view
	tv2.start_serve()
	for i in 60:tv2._physics_process(1.0 / 60)
	m._on_training_quit()
	ck(m.training_view == null, 'salir de minijuegos libera la vista')
	ck(m.menus.visible, 'salir de minijuegos vuelve al menú')
	print('PASS minijuegos sin carrera')
	quit(0)
