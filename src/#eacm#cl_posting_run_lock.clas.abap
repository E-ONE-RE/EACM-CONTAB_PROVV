CLASS /eacm/cl_posting_run_lock DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_process TYPE c LENGTH 10.
    METHODS constructor IMPORTING iv_process TYPE ty_process.
    METHODS acquire RETURNING VALUE(rv_acquired) TYPE abap_bool
      RAISING /eacm/cx_eacm_posting.
    METHODS release RAISING /eacm/cx_eacm_posting.
    CLASS-METHODS is_held
      IMPORTING iv_process TYPE ty_process
      RETURNING VALUE(rv_held) TYPE abap_bool.
  PRIVATE SECTION.
    CLASS-DATA gt_held TYPE SORTED TABLE OF ty_process WITH UNIQUE KEY table_line.
    DATA mv_process TYPE ty_process.
    DATA mv_acquired TYPE abap_bool.
    DATA mo_lock TYPE REF TO if_abap_lock_object.
    DATA mv_table TYPE if_abap_lock_object=>tv_table_name.
ENDCLASS.

CLASS /eacm/cl_posting_run_lock IMPLEMENTATION.
  METHOD constructor.
    mv_process = iv_process.
  ENDMETHOD.

  METHOD is_held.
    "Solo proprieta nella sessione corrente; NON interroga altri job.
    "L'esclusione tra sessioni e demandata esclusivamente all'Enqueue SAP.
    rv_held = xsdbool( line_exists( gt_held[ table_line = iv_process ] ) ).
  ENDMETHOD.

  METHOD acquire.
    rv_acquired = abap_false.
    IF mv_acquired = abap_true.
      rv_acquired = abap_true.
      RETURN.
    ENDIF.
    IF is_held( mv_process ) = abap_true.
      "Non aprire un secondo worker nemmeno in una chiamata annidata.
      RETURN.
    ENDIF.
    DATA lv_name TYPE if_abap_lock_object=>tv_name.
    CASE mv_process.
      WHEN 'MTE'.
        lv_name = '/EACM/EMTE_JOB'.
        mv_table = '/EACM/JOB_MTE'.
      WHEN 'MDE'.
        lv_name = '/EACM/EMDE_JOB'.
        mv_table = '/EACM/JOB_MDE'.
      WHEN 'FIRR'.
        lv_name = '/EACM/EFIRR_JOB'.
        mv_table = '/EACM/JOB_FIRR'.
      WHEN 'FISC'.
        lv_name = '/EACM/EFISC_JOB'.
        mv_table = '/EACM/JOB_FISC'.
      WHEN OTHERS.
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = |Processo di contabilizzazione non valido: { mv_process }.|.
    ENDCASE.
    TRY.
        TEST-SEAM create_posting_lock.
          mo_lock = cl_abap_lock_object_factory=>get_instance( iv_name = lv_name ).
        END-TEST-SEAM.
        "Nessun JOB_UUID: lock generico nel client corrente.
        "X: esclusivo non cumulativo. Scope 1: persiste oltre COMMIT/ROLLBACK.
        "Non attendere: il secondo job lascia la coda e si ripianifica.
        mo_lock->enqueue(
          it_table_mode = VALUE #( ( table_name = mv_table mode = 'X' ) )
          _scope = '1' _wait = abap_false ).
      CATCH cx_abap_foreign_lock.
        RETURN.
      CATCH cx_abap_lock_failure INTO DATA(lx_lock).
        "Lock mancante/configurato male non equivale a job gia attivo.
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = |Impossibile acquisire il lock { lv_name }: { lx_lock->get_text( ) }|.
    ENDTRY.
    INSERT mv_process INTO TABLE gt_held.
    mv_acquired = abap_true.
    rv_acquired = abap_true.
  ENDMETHOD.

  METHOD release.
    "Un tentativo fallito non deve mai rilasciare il lock di un altro worker.
    IF mv_acquired <> abap_true.
      RETURN.
    ENDIF.
    TRY.
        mo_lock->dequeue(
          it_table_mode = VALUE #( ( table_name = mv_table mode = 'X' ) )
          _scope = '1' _synchronous = abap_true ).
      CATCH cx_abap_lock_failure INTO DATA(lx_unlock).
        RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
          EXPORTING iv_text = |Rilascio lock { mv_process } non riuscito: { lx_unlock->get_text( ) }|.
    ENDTRY.
    DELETE TABLE gt_held FROM mv_process.
    CLEAR: mv_acquired, mo_lock.
  ENDMETHOD.
ENDCLASS.


