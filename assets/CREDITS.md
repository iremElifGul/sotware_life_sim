# Kaynaklar

Odadaki modeller, dokular (laminate_floor_02, painted_plaster_wall, white_plaster_02)
ve ortam ışığı için kullanılan HDRI (lythwood_room) Poly Haven'dan alındı:
https://polyhaven.com — lisans CC0 (ticari kullanım serbest, isim vermek gerekmez).

Oda `tools/build_room.py` ile Blender'da kurulup `assets/room.glb` olarak çıkarılır.
Ortam ışığı katsayıları `tools/ibl_sh.py` ile HDRI'dan hesaplanır (`assets/ibl_sh.json`).
